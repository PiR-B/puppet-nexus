# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'

ensure_module_defined('Puppet::Provider::NexusSecretsKey')
require 'puppet/provider/nexus_secrets_key/nexus_secrets_key'

RSpec.describe Puppet::Provider::NexusSecretsKey::NexusSecretsKey do
  include ProviderHelpers

  subject(:provider) { described_class.new }

  let(:vardir) { Dir.mktmpdir }
  let(:record) { File.join(vardir, 'nexus', 'secrets_key') }
  let(:endpoint) { 'secrets/encryption/re-encrypt' }
  let(:refused_login) { Puppet::Transport::NexusRestApi::AuthenticationError.new('authentication error') }

  def sensitive(value)
    Puppet::Pops::Types::PSensitiveType::Sensitive.new(value)
  end

  # The time moves only when the provider pauses
  def fake_clock
    now = Time.at(0)
    allow(Time).to receive(:now) { now }
    allow(Kernel).to receive(:sleep) { |seconds| now += seconds }
  end

  before(:each) do
    Puppet[:vardir] = vardir
    allow(Kernel).to receive(:sleep)
    allow(transport).to receive(:get_request).with(context, 'status').and_return(response({}))
  end

  after(:each) { FileUtils.rm_rf(vardir) }

  describe 'get' do
    it 'reads nothing before a re-encryption' do
      expect(provider.get(context, ['key-2026'])).to eq([])
    end

    it 'waits for Nexus to answer first, as a change of the key file restarts it, also under the same id' do
      calls = 0
      allow(transport).to receive(:get_request).with(context, 'status') do
        calls += 1
        raise Errno::ECONNREFUSED if calls < 3

        response({}, success: false, code: 401)
      end
      expect(transport).not_to receive(:put_request)
      provider.get(context, ['key-2026'])
      expect(calls).to eq(3)
    end

    it 'does not wait without a device configured' do
      allow(Puppet::Util::NetworkDevice::Config).to receive(:devices).and_return({})
      expect(transport).not_to receive(:get_request)
      expect(provider.get(context, ['key-2026'])).to eq([])
    end

    it 'does not wait on a refused login, which the other resources report' do
      allow(Puppet::ResourceApi::Transport).to receive(:inject_device).and_raise(refused_login)
      expect(Kernel).not_to receive(:sleep)
      expect(provider.get(context, ['key-2026'])).to eq([])
    end

    it 'gives up waiting after 300 seconds, without failing' do
      fake_clock
      # every 5 seconds from 0 to 300
      expect(transport).to receive(:get_request).with(context, 'status').exactly(61).times.and_raise(Errno::ECONNREFUSED)
      expect(provider.get(context, ['key-2026'])).to eq([])
    end
  end

  describe 'create' do
    it 'asks for the re-encryption with the key, then records it, readable by its owner only' do
      expect(transport).to receive(:put_request).with(context, endpoint, { 'secretKeyId' => 'key-2026' }).and_return(response({}, code: 202))
      provider.create(context, 'key-2026', { timeout: 10, key_digest: sensitive('a1b2') })
      expect(File.read(record)).to eq("key-2026\na1b2\n")
      expect(File.stat(record).mode & 0o777).to eq(0o600) unless Gem.win_platform?
      resource = provider.get(context, ['key-2026']).first
      expect(resource[:key_digest]).to be_a(Puppet::Pops::Types::PSensitiveType::Sensitive)
      expect(resource[:key_digest].unwrap).to eq('a1b2')
      expect(provider.get(context, ['key-2027'])).to eq([])
    end

    it 'asks again while Nexus restarts, does not know the key yet, or re-encrypts already' do
      calls = 0
      allow(transport).to receive(:put_request).with(context, endpoint, { 'secretKeyId' => 'key-2026' }) do
        calls += 1
        raise Errno::ECONNREFUSED if calls == 1
        next response('Key id not found', success: false, code: 400) if calls == 2

        (calls == 3) ? response('Re-encryption already running', success: false, code: 409) : response({}, code: 202)
      end
      provider.create(context, 'key-2026', { timeout: 60 })
      expect(calls).to eq(4)
      expect(File.read(record)).to eq("key-2026\n")
    end

    it 'asks again while the connection to Nexus cannot be set up' do
      calls = 0
      allow(Puppet::ResourceApi::Transport).to receive(:inject_device) do
        calls += 1
        raise Errno::ECONNREFUSED if calls < 3
      end
      allow(transport).to receive(:put_request).and_return(response({}, code: 202))
      provider.create(context, 'key-2026', { timeout: 60 })
      expect(calls).to eq(3)
    end

    it 'fails with what Nexus answers once the time is out, and records nothing' do
      expect(Kernel).not_to receive(:sleep)
      expect(transport).to receive(:put_request).once.and_return(response("Key id 'key-2026' not found", success: false, code: 400))
      expect { provider.create(context, 'key-2026', { timeout: 0 }) }.to raise_error(Puppet::ResourceError, %r{not found})
      expect(File.exist?(record)).to be(false)
    end

    it 'asks for as long as its timeout, not longer' do
      fake_clock
      # at 0, 5 and 10 seconds
      expect(transport).to receive(:put_request).exactly(3).times.and_return(response('Key id not found', success: false, code: 400))
      expect { provider.create(context, 'key-2026', { timeout: 10 }) }.to raise_error(Puppet::ResourceError, 'Key id not found')
    end

    it 'fails at once on a refused login, and records nothing' do
      allow(Puppet::ResourceApi::Transport).to receive(:inject_device).and_raise(refused_login)
      expect(Kernel).not_to receive(:sleep)
      expect(transport).not_to receive(:put_request)
      expect { provider.create(context, 'key-2026', { timeout: 60 }) }.to raise_error(Puppet::Transport::NexusRestApi::AuthenticationError)
      expect(File.exist?(record)).to be(false)
    end

    it 'fails at once on an answer that will not change, like a refused login' do
      expect(Kernel).not_to receive(:sleep)
      expect(transport).to receive(:put_request).once.and_return(response('Unauthorized', success: false, code: 401))
      expect { provider.create(context, 'key-2026', { timeout: 60 }) }.to raise_error(Puppet::ResourceError, 'Unauthorized')
    end

    it 'fails at once without a device configured' do
      allow(Puppet::Util::NetworkDevice::Config).to receive(:devices).and_return({})
      expect(Kernel).not_to receive(:sleep)
      expect(transport).not_to receive(:put_request)
      expect { provider.create(context, 'key-2026', { timeout: 60 }) }.to raise_error(Puppet::ResourceError, %r{no device configured})
    end
  end

  describe 'the digest of the key' do
    before(:each) do
      allow(transport).to receive(:put_request).and_return(response({}, code: 202))
      provider.create(context, 'key-2026', { timeout: 10, key_digest: sensitive('a1b2') })
    end

    it 'is compared by value, Sensitive or not' do
      expect(provider.insync?(context, 'key-2026', :key_digest, { key_digest: sensitive('a1b2') }, { key_digest: 'a1b2' })).to be(true)
      expect(provider.insync?(context, 'key-2026', :key_digest, { key_digest: sensitive('a1b2') }, { key_digest: sensitive('a1b2') })).to be(true)
      expect(provider.insync?(context, 'key-2026', :key_digest, { key_digest: 'a1b2' }, { key_digest: sensitive('a1b2') })).to be(true)
      expect(provider.insync?(context, 'key-2026', :key_digest, { key_digest: sensitive('a1b2') }, { key_digest: sensitive('c3d4') })).to be(false)
    end

    it 'leaves the other properties to the default comparison' do
      expect(provider.insync?(context, 'key-2026', :ensure, { ensure: 'present' }, { ensure: 'present' })).to be_nil
    end

    it 'refuses another key under the same id, which would make the stored secrets unreadable' do
      expect { provider.update(context, 'key-2026', { key_digest: 'c3d4' }) }.to raise_error(Puppet::ResourceError, %r{not the one the secrets were encrypted with})
      expect(File.read(record)).to eq("key-2026\na1b2\n")
    end
  end

  it 'adds the digest to a record made without one, without asking Nexus again' do
    FileUtils.mkdir_p(File.dirname(record))
    File.write(record, "key-2026\n")
    expect(transport).not_to receive(:put_request)
    provider.update(context, 'key-2026', { key_digest: 'a1b2' })
    expect(File.read(record)).to eq("key-2026\na1b2\n")
  end

  it 'forgets the record of its own key only' do
    FileUtils.mkdir_p(File.dirname(record))
    File.write(record, "key-2026\n")
    provider.delete(context, 'other')
    expect(File.exist?(record)).to be(true)
    provider.delete(context, 'key-2026')
    expect(File.exist?(record)).to be(false)
  end

  it 'makes a record written before readable by its owner only' do
    FileUtils.mkdir_p(File.dirname(record))
    File.write(record, "key-2026\n")
    File.chmod(0o644, record)
    provider.update(context, 'key-2026', { key_digest: 'a1b2' })
    expect(File.stat(record).mode & 0o777).to eq(0o600) unless Gem.win_platform?
  end

  it 'asks again on a server error' do
    expect(transport).to receive(:put_request).twice.and_return(response('starting', success: false, code: 503), response({}, code: 202))
    provider.create(context, 'key-2026', { timeout: 60 })
  end

  it 'stops asking at the time out' do
    expect(Kernel).not_to receive(:sleep)
    expect(transport).to receive(:put_request).once.and_return(response('starting', success: false, code: 503))
    expect { provider.create(context, 'key-2027', { timeout: 0 }) }.to raise_error(Puppet::ResourceError, 'starting')
  end

  it 'redacts the digest, also when it is not given as Sensitive' do
    resource = Puppet::Resource.new('Nexus_secrets_key', 'key-2026', parameters: { key_digest: 'a1b2' })
    expect(Puppet::Type.type(:nexus_secrets_key).new(resource).parameter(:key_digest).sensitive).to be(true)
  end
end
