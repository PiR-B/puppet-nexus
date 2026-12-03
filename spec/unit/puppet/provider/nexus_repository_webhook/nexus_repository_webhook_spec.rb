# frozen_string_literal: true

require 'spec_helper'

ensure_module_defined('Puppet::Provider::NexusRepositoryWebhook')
require 'puppet/provider/nexus_repository_webhook/nexus_repository_webhook'

RSpec.describe Puppet::Provider::NexusRepositoryWebhook::NexusRepositoryWebhook do
  include ProviderHelpers

  subject(:provider) { described_class.new }

  let(:masked) { '#~NXRM~PLACEHOLDER~PASSWORD~#' }
  let(:capabilities) do
    [
      { 'id' => 'w1', 'type' => 'webhook.repository', 'notes' => 'images', 'enabled' => true,
        'properties' => { 'repository' => 'docker-hosted', 'names' => 'component,asset', 'url' => 'https://hooks.example.com/a', 'secret' => masked } },
      { 'id' => 'w2', 'type' => 'webhook.repository', 'notes' => nil, 'enabled' => true,
        'properties' => { 'repository' => 'raw', 'names' => 'asset', 'url' => 'https://hooks.example.com/b' } },
      { 'id' => 'b1', 'type' => 'baseurl', 'notes' => 'images', 'enabled' => true, 'properties' => { 'url' => 'https://nexus.example.com' } },
    ]
  end
  let(:webhook) { { repository: 'docker-hosted', events: ['component'], url: 'https://hooks.example.com/a', enabled: true } }

  before(:each) do
    allow(transport).to receive(:get_request).with(context, 'capabilities').and_return(response(capabilities))
  end

  it 'reads the repository webhooks that have notes, by their notes, the events sorted' do
    expect(provider.get(context, [])).to eq(
      [{ name: 'images', ensure: 'present', repository: 'docker-hosted', events: ['asset', 'component'], url: 'https://hooks.example.com/a', enabled: true }],
    )
  end

  it 'canonicalizes the events to a sorted list' do
    expect(provider.canonicalize(context, [{ name: 'x', events: ['component', 'asset', 'component'] }])).to eq([{ name: 'x', events: ['asset', 'component'] }])
  end

  it 'creates a webhook with its name in the notes and its secret' do
    expect(transport).to receive(:post_request).with(
      context, 'capabilities',
      { 'type' => 'webhook.repository', 'enabled' => true, 'notes' => 'images',
        'properties' => { 'repository' => 'docker-hosted', 'names' => 'component', 'url' => 'https://hooks.example.com/a', 'secret' => 'key' } }
    ).and_return(response({}))
    provider.create(context, 'images', webhook.merge(secret: Puppet::Pops::Types::PSensitiveType::Sensitive.new('key')))
  end

  it 'updates the webhook of its notes, keeping the secret Nexus holds when none is given' do
    expect(transport).to receive(:put_request).with(context, 'capabilities/w1', hash_including('properties' => hash_including('secret' => masked)))
                                              .and_return(response({}))
    provider.update(context, 'images', webhook)
  end

  it 'compares the secret, which Nexus returns masked, with the one last sent' do
    expect(provider.insync?(context, 'images', :secret, {}, { secret: 'key' })).to eq([false, PuppetX::Nexus::SentSecrets::UNRECORDED])
    allow(transport).to receive(:put_request).and_return(response({}))
    provider.update(context, 'images', webhook.merge(secret: Puppet::Pops::Types::PSensitiveType::Sensitive.new('key')))
    expect(provider.insync?(context, 'images', :secret, {}, { secret: 'key' })).to be(true)
    expect(provider.insync?(context, 'images', :secret, {}, { secret: 'rotated' })).to eq([false, PuppetX::Nexus::SentSecrets::CHANGED])
    expect(provider.insync?(context, 'images', :url, {}, {})).to be_nil
  end

  it 'deletes the webhook of its notes, and fails for one that is not found' do
    expect(transport).to receive(:delete_request).with(context, 'capabilities/w1').and_return(response(''))
    provider.delete(context, 'images')
    expect { provider.delete(context, 'other') }.to raise_error(Puppet::ResourceError, 'webhook other not found')
  end

  it 'redacts the secret, also when the manifest does not give it as Sensitive' do
    resource = Puppet::Resource.new('Nexus_repository_webhook', 'images', parameters: webhook.merge(secret: 'plain'))
    expect(Puppet::Type.type(:nexus_repository_webhook).new(resource).parameter(:secret).sensitive).to be(true)
  end

  it 'sends a new secret rather than the one Nexus holds' do
    expect(transport).to receive(:put_request).with(context, 'capabilities/w1', hash_including('properties' => hash_including('secret' => 'new')))
                                              .and_return(response({}))
    provider.update(context, 'images', webhook.merge(secret: Puppet::Pops::Types::PSensitiveType::Sensitive.new('new')))
  end

  context 'with a webhook that has no secret' do
    let(:capabilities) do
      [{ 'id' => 'w3', 'type' => 'webhook.repository', 'notes' => 'images', 'enabled' => true,
         'properties' => { 'repository' => 'docker-hosted', 'names' => 'component', 'url' => 'https://hooks.example.com/a' } }]
    end

    it 'sends none when none is given' do
      expect(transport).to receive(:put_request).with(
        context, 'capabilities/w3',
        { 'type' => 'webhook.repository', 'enabled' => true, 'notes' => 'images',
          'properties' => { 'repository' => 'docker-hosted', 'names' => 'component', 'url' => 'https://hooks.example.com/a' } }
      ).and_return(response({}))
      provider.update(context, 'images', webhook)
    end

    it 'sends the one given' do
      expect(transport).to receive(:put_request).with(context, 'capabilities/w3', hash_including('properties' => hash_including('secret' => 'new')))
                                                .and_return(response({}))
      provider.update(context, 'images', webhook.merge(secret: Puppet::Pops::Types::PSensitiveType::Sensitive.new('new')))
    end
  end
end
