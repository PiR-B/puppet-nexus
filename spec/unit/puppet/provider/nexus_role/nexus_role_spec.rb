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
    allow(transport).to receive(:get_request).with(context, 'security/roles').and_return(response([role]))
    expect(provider.get(context).first).to include(privileges: ['metrics-read', 'team-push'], roles: ['monitoring', 'viewer'])
  end

  it 'canonicalizes the privileges and the roles of the manifest to sorted lists' do
    expect(provider.canonicalize(context, [{ id: 'ci', privileges: ['b', 'a'], roles: ['d', 'c'] }, { id: 'other' }])).to eq(
      [{ id: 'ci', privileges: ['a', 'b'], roles: ['c', 'd'] }, { id: 'other' }],
    )
  end
end
