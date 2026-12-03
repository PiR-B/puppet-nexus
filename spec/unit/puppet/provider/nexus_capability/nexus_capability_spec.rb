# frozen_string_literal: true

require 'spec_helper'

ensure_module_defined('Puppet::Provider::NexusCapability')
require 'puppet/provider/nexus_capability/nexus_capability'

RSpec.describe Puppet::Provider::NexusCapability::NexusCapability do
  include ProviderHelpers

  subject(:provider) { described_class.new }

  let(:capabilities) do
    [
      { 'id' => 'c1', 'type' => 'baseurl', 'notes' => '', 'enabled' => true, 'properties' => { 'url' => 'https://nexus.example.com' } },
      { 'id' => 'c2', 'type' => 'OutreachManagementCapability', 'notes' => 'auto', 'enabled' => true, 'properties' => { 'alwaysRemote' => 'false' } },
      { 'id' => 'c3', 'type' => 'baseurl', 'notes' => 'second', 'enabled' => false, 'properties' => {} },
    ]
  end

  before(:each) do
    allow(transport).to receive(:get_request).with(context, 'capabilities').and_return(response(capabilities))
  end

  it 'reads the first capability of each requested type, an empty note as undef' do
    expect(provider.get(context, ['baseurl'])).to eq(
      [{ name: 'baseurl', ensure: 'present', enabled: true, notes: nil, properties: { 'url' => 'https://nexus.example.com' } }],
    )
    expect(provider.get(context, []).map { |capability| capability[:name] }).to eq(['baseurl', 'OutreachManagementCapability'])
  end

  it 'fails when the rest api fails' do
    allow(transport).to receive(:get_request).with(context, 'capabilities').and_return(response('boom', success: false))
    expect { provider.get(context) }.to raise_error(Puppet::ResourceError, 'boom')
  end

  it 'canonicalizes the properties to strings, as Nexus keeps them' do
    expect(provider.canonicalize(context, [{ name: 'x', properties: { 'enabled' => true, 'port' => 8 }, notes: '' }])).to eq(
      [{ name: 'x', properties: { 'enabled' => 'true', 'port' => '8' }, notes: nil }],
    )
  end

  it 'creates a capability of its type with its properties as strings' do
    expect(transport).to receive(:post_request).with(
      context, 'capabilities', { 'type' => 'baseurl', 'enabled' => true, 'notes' => nil, 'properties' => { 'url' => 'https://nexus.example.com' } }
    ).and_return(response({}))
    provider.create(context, 'baseurl', { enabled: true, properties: { 'url' => 'https://nexus.example.com' } })
  end

  it 'sends the properties and the secrets as strings, as Nexus keeps them' do
    expect(transport).to receive(:post_request).with(
      context, 'capabilities', hash_including('properties' => { 'alwaysRemote' => 'false', 'port' => '8', 'token' => '42' })
    ).and_return(response({}))
    provider.create(context, 'OutreachManagementCapability', { enabled: true, properties: { 'alwaysRemote' => false, 'port' => 8 },
                                                              secrets: Puppet::Pops::Types::PSensitiveType::Sensitive.new({ 'token' => 42 }) })
  end

  it 'reads a capability without properties as one with none' do
    allow(transport).to receive(:get_request).with(context, 'capabilities').and_return(
      response([{ 'id' => 'c4', 'type' => 'rapture.settings', 'notes' => 'n', 'enabled' => true, 'properties' => nil }]),
    )
    expect(provider.get(context, ['rapture.settings'])).to eq([{ name: 'rapture.settings', ensure: 'present', enabled: true, notes: 'n', properties: {} }])
  end

  it 'updates and deletes the capability by the id of its type' do
    expect(transport).to receive(:put_request).with(context, 'capabilities/c1', hash_including('type' => 'baseurl', 'enabled' => false)).and_return(response({}))
    expect(transport).to receive(:delete_request).with(context, 'capabilities/c1').and_return(response(''))
    provider.update(context, 'baseurl', { enabled: false, properties: { 'url' => 'https://nexus.example.com' } })
    provider.delete(context, 'baseurl')
  end

  it 'fails for a type that has no capability, and with what Nexus refuses' do
    expect { provider.delete(context, 'webhook') }.to raise_error(Puppet::ResourceError, 'capability webhook not found')
    allow(transport).to receive(:post_request).and_return(response("Only one capability of type 'BaseURL' can be created", success: false))
    expect { provider.create(context, 'baseurl', { enabled: true, properties: {} }) }.to raise_error(Puppet::ResourceError, %r{Only one})
  end

  it 'reports a note removed from the manifest' do
    is = { ensure: 'present', notes: 'n' }
    expect(provider.insync?(context, 'baseurl', :ensure, is, { ensure: 'present' })).to eq([false, 'no longer set: notes'])
    expect(provider.insync?(context, 'baseurl', :ensure, is, { ensure: 'present', notes: 'n' })).to be_nil
  end

  context 'with a password property, which Nexus returns masked' do
    let(:masked) { '#~NXRM~PLACEHOLDER~PASSWORD~#' }
    let(:is) { { ensure: 'present', properties: { 'url' => 'https://hooks.example.com', 'secret' => masked } } }

    it 'leaves it out of the comparison, given in secrets or in the properties' do
      expect(provider.insync?(context, 'webhook.global', :properties, is, { properties: { 'url' => 'https://hooks.example.com' } })).to be(true)
      expect(provider.insync?(context, 'webhook.global', :properties, is, { properties: { 'url' => 'https://hooks.example.com', 'secret' => 'x' } })).to be(true)
      expect(provider.insync?(context, 'webhook.global', :properties, is, { properties: { 'url' => 'https://other.example.com' } })).to be(false)
    end

    it 'compares the secrets with the ones last sent' do
      expect(provider.insync?(context, 'webhook.global', :secrets, is, { secrets: { 'secret' => 'x' } })).to eq([false, PuppetX::Nexus::SentSecrets::UNRECORDED])
      allow(transport).to receive(:post_request).and_return(response({}))
      provider.create(context, 'webhook.global', { enabled: true, properties: { 'url' => 'https://hooks.example.com' },
                                                   secrets: Puppet::Pops::Types::PSensitiveType::Sensitive.new({ 'secret' => 'x' }) })
      expect(provider.insync?(context, 'webhook.global', :secrets, is, { secrets: { 'secret' => 'x' } })).to be(true)
      expect(provider.insync?(context, 'webhook.global', :secrets, is, { secrets: { 'secret' => 'rotated' } })).to eq([false, PuppetX::Nexus::SentSecrets::CHANGED])
    end

    it 'sends the secrets with the properties' do
      expect(transport).to receive(:post_request).with(
        context, 'capabilities', hash_including('properties' => { 'url' => 'https://hooks.example.com', 'secret' => 'x' })
      ).and_return(response({}))
      provider.create(context, 'webhook.global', { enabled: true, properties: { 'url' => 'https://hooks.example.com' },
                                                   secrets: Puppet::Pops::Types::PSensitiveType::Sensitive.new({ 'secret' => 'x' }) })
    end
  end

  it 'keeps a password Nexus holds that neither the properties nor the secrets give, by sending it back masked' do
    held = [{ 'id' => 'w1', 'type' => 'webhook.global', 'enabled' => true, 'properties' => { 'url' => 'https://a.example.com', 'secret' => '#~NXRM~PLACEHOLDER~PASSWORD~#' } }]
    allow(transport).to receive(:get_request).with(context, 'capabilities').and_return(response(held))
    expect(transport).to receive(:put_request).with(
      context, 'capabilities/w1', hash_including('properties' => { 'url' => 'https://b.example.com', 'secret' => '#~NXRM~PLACEHOLDER~PASSWORD~#' })
    ).and_return(response({}))
    provider.update(context, 'webhook.global', { enabled: true, properties: { 'url' => 'https://b.example.com' } })
  end

  it 'sends a new secret rather than the one Nexus holds' do
    held = [{ 'id' => 'w1', 'type' => 'webhook.global', 'enabled' => true, 'properties' => { 'url' => 'https://a.example.com', 'secret' => '#~NXRM~PLACEHOLDER~PASSWORD~#' } }]
    allow(transport).to receive(:get_request).with(context, 'capabilities').and_return(response(held))
    expect(transport).to receive(:put_request).with(context, 'capabilities/w1', hash_including('properties' => hash_including('secret' => 'new'))).and_return(response({}))
    provider.update(context, 'webhook.global', { enabled: true, properties: { 'url' => 'https://a.example.com' },
                                                 secrets: Puppet::Pops::Types::PSensitiveType::Sensitive.new({ 'secret' => 'new' }) })
  end

  it 'sends the secret of the secrets rather than a property of the same name, on a create and on an update' do
    held = [{ 'id' => 'w1', 'type' => 'webhook.global', 'enabled' => true, 'properties' => { 'url' => 'https://a.example.com', 'secret' => '#~NXRM~PLACEHOLDER~PASSWORD~#' } }]
    allow(transport).to receive(:get_request).with(context, 'capabilities').and_return(response(held))
    should = { enabled: true, properties: { 'url' => 'https://a.example.com', 'secret' => 'in-properties' },
               secrets: Puppet::Pops::Types::PSensitiveType::Sensitive.new({ 'secret' => 'new' }) }
    sent = { 'url' => 'https://a.example.com', 'secret' => 'new' }
    expect(transport).to receive(:post_request).with(context, 'capabilities', hash_including('properties' => sent)).and_return(response({}))
    expect(transport).to receive(:put_request).with(context, 'capabilities/w1', hash_including('properties' => sent)).and_return(response({}))
    provider.create(context, 'webhook.global', should)
    provider.update(context, 'webhook.global', should)
  end

  it 'leaves the repository webhooks to nexus_repository_webhook' do
    hooks = [{ 'id' => 'r1', 'type' => 'webhook.repository', 'notes' => 'images', 'enabled' => true, 'properties' => {} }]
    allow(transport).to receive(:get_request).with(context, 'capabilities').and_return(response(hooks))
    expect(provider.get(context, [])).to eq([])
    expect { provider.create(context, 'webhook.repository', { enabled: true, properties: {} }) }.to raise_error(Puppet::ResourceError, %r{nexus_repository_webhook})
  end
end
