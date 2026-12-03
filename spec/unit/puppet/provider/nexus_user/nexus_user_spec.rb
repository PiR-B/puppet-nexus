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
    allow(transport).to receive(:get_request).with(context, 'security/users?source=default').and_return(response([]))
    # the user ci exists, for the updates called on their own
    allow(transport).to receive(:get_request).with(context, 'security/users?source=default&userId=ci').and_return(
      response([{ 'userId' => 'ci', 'firstName' => 'CI', 'lastName' => 'Pipeline', 'emailAddress' => 'ci@example.com', 'source' => 'default',
                  'status' => 'active', 'readOnly' => false, 'roles' => ['nx-anonymous'], 'externalRoles' => [] }]),
    )
    allow(transport).to receive(:build_uri).with('status').and_return(URI('http://nexus.example.com/service/rest/v1/status'))
    allow(transport).to receive(:build_options) { |credentials| { basic_auth: { user: credentials[0], password: credentials[1] } } }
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

  it 'does not compare the password of a user Nexus has disabled, when the manifest gives no status' do
    expect(http).not_to receive(:get)
    expect(provider.insync?(context, 'ci', :password, { status: 'disabled' }, user.reject { |key, _| key == :status })).to be(true)
  end

  it 'compares the password of a user Nexus has active, when the manifest gives no status' do
    login(false)
    expect(provider.insync?(context, 'ci', :password, { status: 'active' }, user.reject { |key, _| key == :status })).to eq([false, 'password changed'])
  end

  it 'does not manage a password the manifest leaves out' do
    expect(http).not_to receive(:get)
    expect(provider.insync?(context, 'ci', :password, { status: 'active' }, user.reject { |key, _| key == :password })).to be(true)
  end

  describe 'a user managed without a password' do
    let(:current) do
      { ensure: 'present', user_id: 'anonymous', first_name: 'Anonymous', last_name: 'User', email_address: 'anonymous@example.org',
        source: 'default', status: 'disabled', read_only: false, roles: ['nx-anonymous'], external_roles: [] }
    end

    before(:each) do
      allow_set
      allow(context).to receive(:updating).with('anonymous').and_yield
    end

    it 'updates the attributes it gives and sends the others as Nexus has them, without logging in nor changing the password' do
      expect(http).not_to receive(:get)
      expect(transport).not_to receive(:put_request_text)
      expect(transport).to receive(:put_request).with(
        context, 'security/users/anonymous',
        { userId: 'anonymous', firstName: 'Anonymous', lastName: 'User', emailAddress: 'anonymous@example.org', source: 'default', status: 'disabled',
          roles: ['anonymous-public'], externalRoles: [], ensure: 'present' }
      ).and_return(response({}))
      provider.set(context, 'anonymous' => { is: current, should: { ensure: 'present', user_id: 'anonymous', source: 'default', roles: ['anonymous-public'] } })
    end

    it 'keeps the status Nexus has when deciding whether to change a password it is given' do
      allow(http).to receive(:get).and_return(response({}, success: false))
      allow(transport).to receive(:put_request).and_return(response({}))
      expect(transport).not_to receive(:put_request_text)
      provider.set(context, 'anonymous' => { is: current, should: { ensure: 'present', user_id: 'anonymous', roles: ['nx-anonymous'], password: password } })
    end
  end

  it 'creates an active user when the manifest gives no status' do
    expect(transport).to receive(:post_request).with(context, 'security/users', hash_including(status: 'active')).and_return(response({}))
    provider.create(context, 'ci', user.reject { |key, _| key == :status })
  end

  it 'creates a user with the role nx-anonymous when the manifest gives no roles' do
    expect(transport).to receive(:post_request).with(context, 'security/users', hash_including(roles: ['nx-anonymous'])).and_return(response({}))
    provider.create(context, 'ci', user.reject { |key, _| key == :roles })
  end

  it 'creates a user with the roles the manifest gives' do
    expect(transport).to receive(:post_request).with(context, 'security/users', hash_including(roles: ['team'])).and_return(response({}))
    provider.create(context, 'ci', user.merge(roles: ['team']))
  end

  it 'keeps the roles of an existing user when the manifest gives none' do
    allow_set
    allow(context).to receive(:updating).with('jdoe').and_yield
    current = { ensure: 'present', user_id: 'jdoe', first_name: 'J', last_name: 'Doe', email_address: 'jdoe@example.com', source: 'default', status: 'active',
                read_only: false, roles: ['team'], external_roles: [] }
    expect(transport).to receive(:put_request).with(context, 'security/users/jdoe', hash_including(status: 'disabled', roles: ['team'])).and_return(response({}))
    provider.set(context, 'jdoe' => { is: current, should: { ensure: 'present', user_id: 'jdoe', source: 'default', status: 'disabled' } })
  end

  describe 'update called without set' do
    let(:users) do
      [{ 'userId' => 'jdoe', 'firstName' => 'J', 'lastName' => 'Doe', 'emailAddress' => 'jdoe@example.com', 'source' => 'default', 'status' => 'active',
         'readOnly' => false, 'roles' => ['team'], 'externalRoles' => [] },
       { 'userId' => 'jdoe', 'firstName' => 'Other', 'lastName' => 'Directory', 'emailAddress' => 'jdoe@example.net', 'source' => 'LDAP', 'status' => 'active',
         'readOnly' => true, 'roles' => [], 'externalRoles' => ['staff'] }]
    end

    it 'reads the user of that source from Nexus, and sends the attributes the manifest leaves out as Nexus has them' do
      expect(transport).to receive(:get_request).with(context, 'security/users?source=default&userId=jdoe').and_return(response(users))
      expect(transport).to receive(:put_request).with(
        context, 'security/users/jdoe',
        { userId: 'jdoe', firstName: 'J', lastName: 'Doe', emailAddress: 'jdoe@example.com', source: 'default', status: 'disabled', roles: ['team'], externalRoles: [] }
      ).and_return(response({}))
      provider.update(context, 'jdoe', { user_id: 'jdoe', source: 'default', status: 'disabled' })
    end

    it 'reads Nexus again at the next update, not what an earlier set found' do
      allow_set
      allow(context).to receive(:updating).with('jdoe').and_yield
      allow(transport).to receive(:put_request).and_return(response({}))
      provider.set(context, 'jdoe' => { is: { ensure: 'present', user_id: 'jdoe', source: 'default', roles: ['old'] }, should: { ensure: 'present', user_id: 'jdoe', status: 'active' } })
      expect(transport).to receive(:get_request).with(context, 'security/users?source=default&userId=jdoe').and_return(response(users))
      expect(transport).to receive(:put_request).with(context, 'security/users/jdoe', hash_including(firstName: 'J', roles: ['team'])).and_return(response({}))
      provider.update(context, 'jdoe', { user_id: 'jdoe', source: 'default', status: 'disabled' })
    end
  end

  # SimpleProvider#set asks the type whether it is ensurable, and its namevars
  def allow_set
    allow(context).to receive(:type).and_return(double('type', feature?: false, ensurable?: true, namevars: [:user_id])) # rubocop:disable RSpec/VerifiedDoubles
  end

  it 'refuses to create a user without the password, the names or the email address, before asking Nexus' do
    expect(transport).not_to receive(:post_request)
    expect { provider.create(context, 'anonymous', { ensure: 'present', roles: ['nx-anonymous'] }) }.to raise_error(
      Puppet::ResourceError, 'nexus_user[anonymous]: password, first_name, last_name, email_address required to create the user'
    )
  end

  it 'removes a user by its name alone' do
    allow_set
    allow(context).to receive(:deleting).with('old').and_yield
    expect(transport).to receive(:delete_request).with(context, 'security/users/old').and_return(response({}))
    provider.set(context, 'old' => { is: { ensure: 'present', user_id: 'old', status: 'active' }, should: { ensure: 'absent', user_id: 'old' } })
  end

  describe 'the type' do
    def build(attributes)
      Puppet::Type.type(:nexus_user).new(Puppet::Resource.new('Nexus_user', attributes.delete(:title), parameters: attributes))
    end

    it 'takes a user to remove by its name alone' do
      instance = build(title: 'old', ensure: 'absent')
      expect { instance.send(:raise_missing_attrs) }.not_to raise_error
    end

    it 'takes an existing user with its roles only, and leaves its password and status unmanaged' do
      instance = build(title: 'anonymous', roles: ['anonymous-public'])
      expect { instance.send(:raise_missing_attrs) }.not_to raise_error
      expect(instance.parameter(:password)).to be_nil
      expect(instance.parameter(:status)).to be_nil
      expect(instance[:roles]).to eq(['anonymous-public'])
    end

    it 'leaves the roles unmanaged when the manifest gives none' do
      instance = build(title: 'jdoe', status: 'disabled')
      expect { instance.send(:raise_missing_attrs) }.not_to raise_error
      expect(instance.parameter(:roles)).to be_nil
    end
  end

  describe 'external roles' do
    let(:refused) { %r{nexus_user\[ci\]: external_roles are read from an external source \(like LDAP\); Nexus would add them to the roles of a local user} }

    it 'refuses them on a local user when comparing, so that a noop run fails too' do
      expect { provider.insync?(context, 'ci', :external_roles, { external_roles: [] }, user.merge(external_roles: ['nx-admin'])) }.to raise_error(Puppet::ResourceError, refused)
      expect { provider.insync?(context, 'ci', :external_roles, {}, user.merge(source: nil, external_roles: ['nx-admin'])) }.to raise_error(Puppet::ResourceError, refused)
    end

    it 'compares an empty list on a local user and the roles of an external user as any property' do
      expect(provider.insync?(context, 'ci', :external_roles, { external_roles: [] }, user.merge(external_roles: []))).to be_nil
      expect(provider.insync?(context, 'ci', :external_roles, {}, user.merge(source: 'LDAP', external_roles: ['staff']))).to be_nil
    end

    it 'refuses to create a local user with them, before asking Nexus' do
      expect(transport).not_to receive(:post_request)
      expect { provider.create(context, 'ci', user.merge(external_roles: ['nx-admin'])) }.to raise_error(Puppet::ResourceError, refused)
    end

    it 'creates a local user without sending an empty list' do
      expect(transport).to receive(:post_request).with(context, 'security/users', hash_excluding(:externalRoles)).and_return(response({}))
      provider.create(context, 'ci', user.merge(external_roles: []))
    end

    it 'refuses to update a local user with them, before asking Nexus' do
      expect(transport).not_to receive(:put_request)
      expect { provider.update(context, 'ci', user.merge(external_roles: ['nx-admin'])) }.to raise_error(Puppet::ResourceError, refused)
    end

    it 'sends no external roles for a local user, whatever Nexus returned' do
      allow_set
      allow(context).to receive(:updating).with('ci').and_yield
      current = { ensure: 'present', user_id: 'ci', first_name: 'CI', last_name: 'P', email_address: 'ci@example.com', source: 'default',
                  status: 'disabled', read_only: false, roles: ['nx-anonymous'], external_roles: ['nx-admin'] }
      expect(transport).to receive(:put_request).with(context, 'security/users/ci', hash_including(roles: ['team'], externalRoles: [])).and_return(response({}))
      provider.set(context, 'ci' => { is: current, should: { ensure: 'present', user_id: 'ci', source: 'default', roles: ['team'] } })
    end

    it 'sends the external roles of an external user as Nexus has them' do
      allow_set
      allow(context).to receive(:updating).with('jdoe').and_yield
      current = { ensure: 'present', user_id: 'jdoe', first_name: 'J', last_name: 'Doe', email_address: 'jdoe@example.com', source: 'LDAP',
                  status: 'active', read_only: true, roles: [], external_roles: ['staff'] }
      expect(transport).to receive(:put_request).with(context, 'security/users/jdoe', hash_including(source: 'LDAP', roles: ['team'], externalRoles: ['staff'])).and_return(response({}))
      provider.set(context, 'jdoe' => { is: current, should: { ensure: 'present', user_id: 'jdoe', source: 'LDAP', roles: ['team'] } })
    end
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
    allow(transport).to receive(:get_request).with(context, 'security/users?source=default').and_return(
      response([{ 'userId' => 'ci', 'roles' => ['nx-anonymous', 'nx-admin'], 'externalRoles' => ['b', 'a'] }]),
    )
    expect(provider.get(context).first).to include(roles: ['nx-admin', 'nx-anonymous'], external_roles: ['a', 'b'])
    expect(provider.canonicalize(context, [{ user_id: 'ci', roles: ['nx-anonymous', 'nx-admin'] }])).to eq([{ user_id: 'ci', roles: ['nx-admin', 'nx-anonymous'] }])
  end

  describe 'the users read' do
    let(:local_admin) { { 'userId' => 'admin', 'source' => 'default', 'status' => 'active', 'readOnly' => false, 'roles' => ['nx-admin'], 'externalRoles' => [] } }
    let(:ldap_admin) { { 'userId' => 'admin', 'source' => 'LDAP', 'status' => 'active', 'readOnly' => true, 'roles' => [], 'externalRoles' => ['staff'] } }
    let(:ldap_user) { { 'userId' => 'jdoe', 'source' => 'LDAP', 'status' => 'active', 'readOnly' => true, 'roles' => [], 'externalRoles' => ['staff'] } }
    let(:ldap_prefix) { { 'userId' => 'jdoe2', 'source' => 'LDAP', 'status' => 'active', 'readOnly' => true, 'roles' => [], 'externalRoles' => [] } }

    before(:each) do
      allow(transport).to receive(:get_request).with(context, 'security/users?source=default').and_return(response([local_admin]))
    end

    it 'are the local ones: no external source (LDAP) is queried, and an LDAP user with the id of a local one is not read' do
      expect(transport).not_to receive(:get_request).with(context, 'security/users')
      expect(transport).not_to receive(:get_request).with(context, start_with('security/users?userId='))
      expect(provider.get(context).map { |user| [user[:user_id], user[:source]] }).to eq([['admin', 'default']])
      expect(provider.get(context, ['admin']).map { |user| [user[:user_id], user[:source]] }).to eq([['admin', 'default']])
    end

    it 'include a user of another source the catalog names, looked up by its exact id' do
      expect(transport).to receive(:get_request).with(context, 'security/users?userId=jdoe').and_return(response([ldap_user, ldap_prefix]))
      expect(provider.get(context, ['jdoe']).map { |user| [user[:user_id], user[:source]] }).to eq([['admin', 'default'], ['jdoe', 'LDAP']])
    end

    it 'never take an external user for a local one the search also returns' do
      allow(transport).to receive(:get_request).with(context, 'security/users?userId=ci').and_return(response([local_admin.merge('userId' => 'ci')]))
      expect(provider.get(context, ['ci']).map { |user| user[:user_id] }).to eq(['admin'])
    end

    it 'make a local user whose id only an LDAP user has yet, rather than update the LDAP one' do
      allow_set
      allow(context).to receive(:updating).with('admin').and_yield
      allow(transport).to receive(:get_request).with(context, 'security/users?source=default&userId=admin').and_return(response([]))
      expect(transport).not_to receive(:put_request)
      expect(transport).to receive(:post_request).with(context, 'security/users', hash_including(userId: 'admin', source: 'default', roles: ['nx-admin'])).and_return(response({}))
      is = provider.canonicalize(context, [provider.keys_to_snake_case(ldap_admin.merge('ensure' => 'present'))]).first
      provider.set(context, 'admin' => { is: is, should: user.merge(ensure: 'present', user_id: 'admin', roles: ['nx-admin']) })
    end
  end
end
