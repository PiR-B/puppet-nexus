# frozen_string_literal: true

require 'spec_helper'

ensure_module_defined('Puppet::Provider::NexusLdapServer')
require 'puppet/provider/nexus_ldap_server/nexus_ldap_server'

RSpec.describe Puppet::Provider::NexusLdapServer::NexusLdapServer do
  include ProviderHelpers

  subject(:provider) { described_class.new }

  let(:server) do
    {
      'id' => 'x1', 'name' => 'directory', 'protocol' => 'LDAPS', 'useTrustStore' => true, 'host' => 'ldap.example.com',
      'port' => 636, 'searchBase' => 'dc=example,dc=com', 'authScheme' => 'SIMPLE', 'authRealm' => nil,
      'authUsername' => 'uid=nexus', 'groupType' => 'DYNAMIC', 'userLdapFilter' => '', 'userMemberOfAttribute' => 'memberOf'
    }
  end

  before(:each) do
    allow(transport).to receive(:get_request).with(context, 'security/ldap').and_return(response([server]))
  end

  it 'reads the values in the case the type uses, an empty string as undef' do
    expect(provider.get(context, ['directory']).first).to include(
      name: 'directory', protocol: 'ldaps', group_type: 'dynamic', user_ldap_filter: nil, port: 636, use_trust_store: true,
    )
  end

  it 'sends the values in the case the rest api uses, with the password' do
    expect(transport).to receive(:post_request).with(
      context, 'security/ldap',
      hash_including('name' => 'directory', 'protocol' => 'LDAPS', 'groupType' => 'DYNAMIC', 'authPassword' => 'secret', 'userBaseDn' => nil)
    ).and_return(response({}))
    provider.create(context, 'directory', { protocol: 'ldaps', group_type: 'dynamic', auth_password: Puppet::Pops::Types::PSensitiveType::Sensitive.new('secret') })
  end

  it 'updates with the id of the server' do
    expect(transport).to receive(:put_request).with(context, 'security/ldap/directory', hash_including('id' => 'x1', 'port' => 389))
                                              .and_return(response({}))
    provider.update(context, 'directory', { protocol: 'ldap', port: 389, auth_password: 'secret' })
  end

  it 'redacts the bind password, also when the manifest does not give it as Sensitive' do
    resource = Puppet::Resource.new('Nexus_ldap_server', 'directory', parameters: { host: 'ldap.example.com', port: 389, search_base: 'dc=example', auth_password: 'plain' })
    instance = Puppet::Type.type(:nexus_ldap_server).new(resource)
    expect(instance.parameter(:auth_password).sensitive).to be(true)
    expect(instance.parameter(:auth_password).should).to be_a(Puppet::Pops::Types::PSensitiveType::Sensitive)
  end

  it 'never compares the bind password, which Nexus does not return' do
    expect(provider.insync?(context, 'directory', :auth_password, {}, { auth_password: 'secret' })).to be(true)
  end

  it 'fails for a server that is not found' do
    expect { provider.update(context, 'unknown', { protocol: 'ldap' }) }.to raise_error(Puppet::ResourceError, 'LDAP server unknown not found')
  end

  it 'reports an optional attribute removed from the manifest' do
    is = { ensure: 'present', user_ldap_filter: '(objectClass=person)' }
    expect(provider.insync?(context, 'directory', :ensure, is, { ensure: 'present' })).to eq([false, 'no longer set: user_ldap_filter'])
  end
end
