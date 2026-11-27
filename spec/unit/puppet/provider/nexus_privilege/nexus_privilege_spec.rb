# frozen_string_literal: true

require 'spec_helper'

ensure_module_defined('Puppet::Provider::NexusPrivilege')
require 'puppet/provider/nexus_privilege/nexus_privilege'

RSpec.describe Puppet::Provider::NexusPrivilege::NexusPrivilege do
  include ProviderHelpers

  subject(:provider) { described_class.new }

  let(:privileges) do
    [
      { 'type' => 'application', 'name' => 'nx-metrics-all', 'description' => 'All permissions for Metrics', 'readOnly' => true,
        'actions' => ['ALL'], 'domain' => 'metrics' },
      { 'type' => 'application', 'name' => 'metrics-read', 'description' => '', 'readOnly' => false, 'actions' => ['READ'], 'domain' => 'metrics' },
      { 'type' => 'repository-content-selector', 'name' => 'team-push', 'description' => 'Push', 'readOnly' => false,
        'actions' => ['READ', 'ADD', 'BROWSE'], 'format' => 'docker', 'repository' => 'docker-hosted', 'contentSelector' => 'team-images' },
      { 'type' => 'wildcard', 'name' => 'metrics-wild', 'description' => '', 'readOnly' => false, 'pattern' => 'nexus:metrics:read' },
    ]
  end

  before(:each) do
    allow(transport).to receive(:get_request).with(context, 'security/privileges').and_return(response(privileges))
  end

  describe 'get' do
    it 'reads a privilege with its actions sorted in lower case, an empty description as undef' do
      expect(provider.get(context, ['team-push', 'metrics-read'])).to eq(
        [
          { name: 'metrics-read', ensure: 'present', type: 'application', description: nil, actions: ['read'], format: nil, repository: nil,
            content_selector: nil, domain: 'metrics', script_name: nil, pattern: nil },
          { name: 'team-push', ensure: 'present', type: 'repository-content-selector', description: 'Push', actions: ['add', 'browse', 'read'],
            format: 'docker', repository: 'docker-hosted', content_selector: 'team-images', domain: nil, script_name: nil, pattern: nil },
        ],
      )
    end

    it 'leaves the built-in privileges out of a listing, not out of a request by name' do
      expect(provider.get(context, []).map { |privilege| privilege[:name] }).to eq(['metrics-read', 'team-push', 'metrics-wild'])
      expect(provider.get(context).map { |privilege| privilege[:name] }).to eq(['metrics-read', 'team-push', 'metrics-wild'])
      expect(provider.get(context, ['nx-metrics-all']).map { |privilege| privilege[:name] }).to eq(['nx-metrics-all'])
    end

    it 'fails when the rest api fails' do
      allow(transport).to receive(:get_request).with(context, 'security/privileges').and_return(response('boom', success: false))
      expect { provider.get(context) }.to raise_error(Puppet::ResourceError, 'boom')
    end
  end

  describe 'create' do
    it 'posts to the endpoint of the type, the actions in upper case and only the fields of the type' do
      expect(transport).to receive(:post_request).with(
        context, 'security/privileges/repository-content-selector',
        { 'name' => 'team-push', 'description' => nil, 'actions' => ['READ', 'ADD'], 'format' => 'docker', 'repository' => 'docker-hosted',
          'contentSelector' => 'team-images' }
      ).and_return(response({}))
      provider.create(context, 'team-push', { type: 'repository-content-selector', actions: ['read', 'add'], format: 'docker',
                                              repository: 'docker-hosted', content_selector: 'team-images', domain: nil })
    end

    it 'posts a wildcard privilege with its pattern' do
      expect(transport).to receive(:post_request).with(
        context, 'security/privileges/wildcard', { 'name' => 'w', 'description' => 'd', 'pattern' => 'nexus:metrics:read' }
      ).and_return(response({}))
      provider.create(context, 'w', { type: 'wildcard', description: 'd', pattern: 'nexus:metrics:read' })
    end

    it 'refuses a privilege missing an attribute of its type' do
      expect(transport).not_to receive(:post_request)
      expect { provider.create(context, 'p', { type: 'repository-view', actions: ['read'], format: 'raw' }) }
        .to raise_error(Puppet::ResourceError, 'type repository-view needs repository')
    end

    it 'refuses an attribute of another type, which Nexus would ignore' do
      expect(transport).not_to receive(:post_request)
      expect { provider.create(context, 'p', { type: 'application', actions: ['read'], domain: 'metrics', repository: 'raw' }) }
        .to raise_error(Puppet::ResourceError, 'type application does not take repository')
    end

    it 'refuses a privilege without a type' do
      expect(transport).not_to receive(:post_request)
      expect { provider.create(context, 'p', { pattern: 'nexus:*' }) }.to raise_error(Puppet::ResourceError, 'type is required')
    end

    it 'fails with what Nexus refuses' do
      allow(transport).to receive(:post_request).and_return(response('Invalid repository', success: false))
      expect { provider.create(context, 'p', { type: 'repository-view', actions: ['read'], format: 'raw', repository: 'nosuch' }) }
        .to raise_error(Puppet::ResourceError, 'Invalid repository')
    end
  end

  describe 'update' do
    it 'puts to the endpoint of the type at the url encoded name' do
      expect(transport).to receive(:put_request).with(
        context, 'security/privileges/application/metrics-read', { 'name' => 'metrics-read', 'description' => nil, 'actions' => ['ALL'], 'domain' => 'metrics' }
      ).and_return(response({}))
      provider.update(context, 'metrics-read', { type: 'application', actions: ['all'], domain: 'metrics' })
    end

    it 'deletes and creates again a privilege whose type changes' do
      expect(transport).to receive(:delete_request).with(context, 'security/privileges/metrics-wild').ordered.and_return(response({}))
      expect(transport).to receive(:post_request).with(
        context, 'security/privileges/application', { 'name' => 'metrics-wild', 'description' => nil, 'actions' => ['READ'], 'domain' => 'metrics' }
      ).ordered.and_return(response({}))
      expect(transport).not_to receive(:put_request)
      provider.update(context, 'metrics-wild', { type: 'application', actions: ['read'], domain: 'metrics' })
    end
  end

  it 'updates at the url encoded name' do
    allow(transport).to receive(:get_request).with(context, 'security/privileges').and_return(
      response([{ 'type' => 'application', 'name' => 'a b', 'readOnly' => false, 'actions' => ['READ'], 'domain' => 'metrics' }]),
    )
    expect(transport).to receive(:put_request).with(context, 'security/privileges/application/a%20b', hash_including('name' => 'a b')).and_return(response({}))
    provider.update(context, 'a b', { type: 'application', actions: ['read'], domain: 'metrics' })
  end

  it 'deletes at the url encoded name' do
    expect(transport).to receive(:delete_request).with(context, 'security/privileges/a%20b').and_return(response({}))
    provider.delete(context, 'a b')
  end

  it 'canonicalizes the actions to a sorted lower case list and an empty description to undef' do
    expect(provider.canonicalize(context, [{ name: 'p', actions: ['READ', 'browse', 'read'], description: '' }])).to eq(
      [{ name: 'p', actions: ['browse', 'read'], description: nil }],
    )
  end

  describe 'insync?' do
    let(:is) { { ensure: 'present', type: 'application', description: 'd', actions: ['read'], domain: 'metrics' } }

    it 'reports a description removed from the manifest' do
      should = { ensure: 'present', type: 'application', actions: ['read'], domain: 'metrics' }
      expect(provider.insync?(context, 'p', :ensure, is, should)).to eq([false, 'no longer set: description'])
    end

    it 'leaves the attributes of the former type to the change of type' do
      should = { ensure: 'present', type: 'wildcard', description: 'd', pattern: 'nexus:metrics:read' }
      expect(provider.insync?(context, 'p', :ensure, is, should)).to be_nil
    end

    it 'leaves the other properties to the default comparison' do
      expect(provider.insync?(context, 'p', :actions, is, { ensure: 'present', actions: ['all'] })).to be_nil
      expect(provider.insync?(context, 'p', :ensure, { ensure: 'absent' }, { ensure: 'present' })).to be_nil
    end
  end
end
