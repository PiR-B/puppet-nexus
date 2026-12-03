# frozen_string_literal: true

require 'spec_helper'

ensure_module_defined('Puppet::Provider::NexusRole')
require 'puppet/provider/nexus_role/nexus_role'

RSpec.describe Puppet::Provider::NexusRole::NexusRole do
  include ProviderHelpers

  subject(:provider) { described_class.new }

  it 'reads the privileges and the roles sorted, whatever order Nexus returns them in' do
    role = { 'id' => 'ci', 'source' => 'default', 'name' => 'ci', 'description' => 'ci', 'readOnly' => false,
             'privileges' => ['team-push', 'metrics-read'], 'roles' => ['viewer', 'monitoring'] }
    allow(transport).to receive(:get_request).with(context, 'security/roles?source=default').and_return(response([role]))
    expect(provider.get(context).first).to include(privileges: ['metrics-read', 'team-push'], roles: ['monitoring', 'viewer'])
  end

  it 'reads only the roles of Nexus, not the groups of an LDAP server listed as roles' do
    expect(transport).to receive(:get_request).with(context, 'security/roles?source=default').and_return(response([]))
    expect(provider.get(context)).to eq([])
  end

  it 'canonicalizes the privileges and the roles of the manifest to sorted lists' do
    expect(provider.canonicalize(context, [{ id: 'ci', privileges: ['b', 'a'], roles: ['d', 'c'] }, { id: 'other' }])).to eq(
      [{ id: 'ci', privileges: ['a', 'b'], roles: ['c', 'd'] }, { id: 'other' }],
    )
  end

  describe 'the payloads' do
    let(:held) do
      { 'id' => 'ci', 'source' => 'default', 'name' => 'ci', 'description' => 'The CI pipelines', 'readOnly' => false,
        'privileges' => ['nx-metrics-all'], 'roles' => ['viewer'] }
    end

    before(:each) do
      allow(context).to receive(:type).and_return(double('type', feature?: false, ensurable?: true, namevars: [:id])) # rubocop:disable RSpec/VerifiedDoubles
      allow(context).to receive(:updating).and_yield
      allow(transport).to receive(:get_request).with(context, 'security/roles?source=default').and_return(response([held]))
    end

    it 'create a role in the case the rest api uses, without what is for Nexus to say' do
      expect(transport).to receive(:post_request).with(
        context, 'security/roles', { id: 'ci', name: 'ci', description: 'd', privileges: ['nx-metrics-all'], roles: [] }
      ).and_return(response({}))
      provider.create(context, 'ci', { ensure: 'present', id: 'ci', description: 'd', privileges: ['nx-metrics-all'], roles: [], read_only: false })
    end

    it 'keep the description Nexus has when the manifest leaves it out' do
      expect(transport).to receive(:put_request).with(
        context, 'security/roles/ci', { id: 'ci', name: 'ci', description: 'The CI pipelines', privileges: ['nx-metrics-all', 'team-push'], roles: ['viewer'] }
      ).and_return(response({}))
      is = provider.get(context).first
      provider.set(context, 'ci' => { is: is, should: { ensure: 'present', id: 'ci', privileges: ['nx-metrics-all', 'team-push'] } })
    end

    it 'read the role from Nexus when update is called on its own' do
      expect(transport).to receive(:put_request).with(context, 'security/roles/ci', hash_including(description: 'The CI pipelines', roles: [])).and_return(response({}))
      provider.update(context, 'ci', { id: 'ci', roles: [] })
    end
  end
end
