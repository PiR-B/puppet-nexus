# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'
require 'puppet/transport/nexus_rest_api'

RSpec.describe Puppet::Transport::NexusRestApi do
  let(:http) { instance_double(Puppet::HTTP::Client) }
  let(:context) { double('context', debug: nil) } # rubocop:disable RSpec/VerifiedDoubles
  let(:dir) { Dir.mktmpdir }
  let(:connection_info) do
    { address: 'nexus.example.com', port: 8081, username: 'admin', password: Puppet::Pops::Types::PSensitiveType::Sensitive.new('new-password'),
      tmp_pw_file: File.join(dir, 'admin.password') }
  end

  def response(code)
    instance_double(Puppet::HTTP::Response, code: code, success?: code < 300, body: '{}')
  end

  # Nexus accepts the given user and password only
  def nexus_accepts(password, user: 'admin')
    accepted = ->(options) { options[:basic_auth] == { user: user, password: password } }
    allow(http).to receive(:get) { |_uri, options:, **| response(accepted.call(options) ? 200 : 401) }
    allow(http).to receive(:put) { |_uri, _body, options:, **| response(accepted.call(options) ? 204 : 401) }
  end

  before(:each) do
    allow(Puppet.runtime).to receive(:[]).and_call_original
    allow(Puppet.runtime).to receive(:[]).with(:http).and_return(http)
  end

  after(:each) { FileUtils.rm_rf(dir) }

  it 'logs in with the configured password' do
    nexus_accepts('new-password')
    expect(described_class.new(context, connection_info).get_request(context, 'status').code).to eq(200)
  end

  it 'falls back to the initial admin password of a new installation' do
    File.write(connection_info[:tmp_pw_file], "initial\n")
    nexus_accepts('initial')
    expect(described_class.new(context, connection_info).get_request(context, 'status').code).to eq(200)
  end

  it 'logs in with the configured user, and with the initial password as the user admin' do
    nexus_accepts('new-password', user: 'deployer')
    expect(described_class.new(context, connection_info.merge(username: 'deployer')).get_request(context, 'status').code).to eq(200)

    File.write(connection_info[:tmp_pw_file], "initial\n")
    nexus_accepts('initial')
    expect(described_class.new(context, connection_info.merge(username: 'deployer')).get_request(context, 'status').code).to eq(200)
  end

  it 'falls back to the previous password while Nexus has it, then uses the new one once Nexus has it' do
    nexus_accepts('old-password')
    transport = described_class.new(context, connection_info.merge(previous_password: Puppet::Pops::Types::PSensitiveType::Sensitive.new('old-password')))
    expect(transport.get_request(context, 'status').code).to eq(200)

    # the admin user gets the new password
    nexus_accepts('new-password')
    expect(transport.put_request(context, 'security/users/x', {}).code).to eq(204)
    expect(transport.get_request(context, 'status').code).to eq(200)
  end

  it 'fails when Nexus accepts none of them' do
    nexus_accepts('something-else')
    expect { described_class.new(context, connection_info) }.to raise_error(described_class::AuthenticationError, 'authentication error')
  end

  it 'tells a Nexus that answers but does not run yet from a refused login' do
    allow(http).to receive(:get).and_return(response(503))
    expect { described_class.new(context, connection_info) }.to raise_error(described_class::UnavailableError, %r{503})
  end

  it 'keeps the credentials Nexus accepts, and tries the others only after a 401' do
    previous = Puppet::Pops::Types::PSensitiveType::Sensitive.new('old-password')
    tries = []
    allow(http).to receive(:get) do |_uri, options:, **|
      tries << options[:basic_auth][:password]
      response((options[:basic_auth][:password] == 'old-password') ? 200 : 401)
    end
    transport = described_class.new(context, connection_info.merge(previous_password: previous))
    transport.get_request(context, 'status')
    expect(tries).to eq(['new-password', 'old-password', 'old-password'])

    # a server error is not a refused login: no other password is tried, nor read
    File.write(connection_info[:tmp_pw_file], "initial\n")
    allow(http).to receive(:get).and_return(response(500))
    expect(http).to receive(:get).once
    expect(File).not_to receive(:read).with(connection_info[:tmp_pw_file])
    expect(transport.get_request(context, 'status').code).to eq(500)
  end

  it 'does not read the initial admin password while the configured one works' do
    File.write(connection_info[:tmp_pw_file], "initial\n")
    nexus_accepts('new-password')
    expect(File).not_to receive(:read).with(connection_info[:tmp_pw_file])
    described_class.new(context, connection_info).get_request(context, 'status')
  end

  describe 'the address of the rest api' do
    before(:each) { nexus_accepts('new-password') }

    it 'is http on the given port under /service/rest/ by default' do
      transport = described_class.new(context, connection_info)
      expect(transport.build_uri('status').to_s).to eq('http://nexus.example.com:8081/service/rest/v1/status')
      expect(transport.build_uri('cleanup-policies', 'internal').to_s).to eq('http://nexus.example.com:8081/service/rest/internal/cleanup-policies')
      expect(transport.build_options(['u', 'p'])).to eq(basic_auth: { user: 'u', password: 'p' })
    end

    it 'takes the protocol, and trusts the certificate authorities of the system over https' do
      transport = described_class.new(context, connection_info.merge(protocol: 'https', port: 8443))
      expect(transport.build_uri('status').to_s).to eq('https://nexus.example.com:8443/service/rest/v1/status')
      expect(transport.build_options(['u', 'p'])).to eq(basic_auth: { user: 'u', password: 'p' }, include_system_store: true)
    end

    it 'takes the base uri of a Nexus under a context path, with or without its slashes and v1' do
      ['/nexus/service/rest/v1/', 'nexus/service/rest/v1', '/nexus/service/rest/'].each do |uri|
        transport = described_class.new(context, connection_info.merge(uri: uri))
        expect(transport.build_uri('status').to_s).to eq('http://nexus.example.com:8081/nexus/service/rest/v1/status')
        expect(transport.build_uri('x', 'internal').to_s).to eq('http://nexus.example.com:8081/nexus/service/rest/internal/x')
      end
    end

    it 'checks the login at that address' do
      expect(http).to receive(:get).with(URI('https://nexus.example.com:8443/nexus/service/rest/v1/status'), hash_including(options: hash_including(include_system_store: true)))
                                   .and_return(response(200))
      described_class.new(context, connection_info.merge(protocol: 'https', port: 8443, uri: '/nexus/service/rest/v1/'))
    end
  end
end
