# frozen_string_literal: true

require 'spec_helper'

ensure_module_defined('Puppet::Provider::NexusUser')
require 'puppet/provider/nexus_user/nexus_user'

RSpec.describe Puppet::Provider::NexusUser::NexusUser do
  include ProviderHelpers

  subject(:provider) { described_class.new }

  let(:http) { instance_double(Puppet::HTTP::Client) }
  let(:password) { Puppet::Pops::Types::PSensitiveType::Sensitive.new('secret') }
  let(:user) do
    { first_name: 'CI', last_name: 'Pipeline', email_address: 'ci@example.com', source: 'default', status: 'active', roles: ['nx-anonymous'], password: password }
  end

  before(:each) do
    allow(transport).to receive(:build_uri).with('status').and_return(URI('http://nexus.example.com/service/rest/v1/status'))
    allow(Puppet.runtime).to receive(:[]).and_call_original
    allow(Puppet.runtime).to receive(:[]).with(:http).and_return(http)
  end

  def login(success)
    allow(http).to receive(:get).with(anything, options: { basic_auth: { user: 'ci', password: 'secret' } }).and_return(response({}, success: success))
  end

  it 'creates a user with the password itself, not its Sensitive wrapper' do
    expect(transport).to receive(:post_request).with(context, 'security/users', hash_including(password: 'secret', firstName: 'CI')).and_return(response({}))
    provider.create(context, 'ci', user)
  end

  it 'compares the password by logging in, reports it without the value, and changes nothing while comparing' do
    login(false)
    expect(transport).not_to receive(:put_request_text)
    expect(provider.insync?(context, 'ci', :password, {}, user)).to eq([false, 'password changed'])
    login(true)
    expect(provider.insync?(context, 'ci', :password, {}, user)).to be(true)
    expect(provider.insync?(context, 'ci', :roles, {}, user)).to be_nil
  end

  it 'does not compare the password of a user who cannot log in, nor change it' do
    expect(http).not_to receive(:get)
    expect(transport).not_to receive(:put_request_text)
    expect(provider.insync?(context, 'ci', :password, {}, user.merge(status: 'disabled'))).to be(true)
    allow(transport).to receive(:put_request).and_return(response({}))
    provider.update(context, 'ci', user.merge(status: 'disabled'))
  end

  it 'updates the user without the password, then changes the password when the login fails' do
    login(false)
    expect(transport).to receive(:put_request).with(context, 'security/users/ci', hash_excluding(:password)).ordered.and_return(response({}))
    expect(transport).to receive(:put_request_text).with(context, 'security/users/ci/change-password', 'secret').ordered.and_return(response({}))
    provider.update(context, 'ci', user)
  end

  it 'keeps the password the user can log in with' do
    login(true)
    allow(transport).to receive(:put_request).and_return(response({}))
    expect(transport).not_to receive(:put_request_text)
    provider.update(context, 'ci', user)
  end

  it 'fails with what Nexus refuses' do
    allow(transport).to receive(:post_request).and_return(response('refused', success: false))
    expect { provider.create(context, 'ci', user) }.to raise_error(Puppet::ResourceError, 'refused')
  end

  context 'with a password the manifest does not give as Sensitive' do
    let(:attributes) { { password: 'plain', first_name: 'CI', last_name: 'P', email_address: 'ci@example.com' } }

    it 'is redacted in the logs, the reports and the debug output, as if it were' do
      instance = Puppet::Type.type(:nexus_user).new(Puppet::Resource.new('Nexus_user', 'ci', parameters: attributes))
      expect(instance.parameter(:password).sensitive).to be(true)
      expect(instance.parameter(:password).should).to be_a(Puppet::Pops::Types::PSensitiveType::Sensitive)
      expect(instance.parameter(:first_name).sensitive).to be_falsey
    end

    it 'is wrapped in Sensitive when the resource is built from a hash' do
      instance = Puppet::Type.type(:nexus_user).new(attributes.merge(user_id: 'ci'))
      expect(instance.parameter(:password).should).to be_a(Puppet::Pops::Types::PSensitiveType::Sensitive)
    end
  end

  it 'reads and canonicalizes the roles sorted, whatever order Nexus returns them in' do
    allow(transport).to receive(:get_request).with(context, 'security/users').and_return(
      response([{ 'userId' => 'ci', 'roles' => ['nx-anonymous', 'nx-admin'], 'externalRoles' => ['b', 'a'] }]),
    )
    expect(provider.get(context).first).to include(roles: ['nx-admin', 'nx-anonymous'], external_roles: ['a', 'b'])
    expect(provider.canonicalize(context, [{ user_id: 'ci', roles: ['nx-anonymous', 'nx-admin'] }])).to eq([{ user_id: 'ci', roles: ['nx-admin', 'nx-anonymous'] }])
  end
end
