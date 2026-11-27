# frozen_string_literal: true

require 'spec_helper'

ensure_module_defined('Puppet::Provider::NexusRepository')
require 'puppet/provider/nexus_repository/nexus_repository'

RSpec.describe Puppet::Provider::NexusRepository::NexusRepository do
  include ProviderHelpers

  subject(:provider) { described_class.new }

  let(:is) do
    {
      ensure: 'present',
      attributes: {
        'online' => true,
        'storage' => { 'blobStoreName' => 'npm', 'strictContentTypeValidation' => true, 'writePolicy' => 'ALLOW' },
        'proxy' => { 'remoteUrl' => 'https://registry.npmjs.org', 'preserveEncodedCharacters' => false },
        'cleanup' => { 'policyNames' => ['unused'] },
        'group' => { 'memberNames' => ['a', 'b'] },
      },
    }
  end

  def insync(attributes)
    provider.insync?(context, 'npm', :attributes, is, { ensure: 'present', attributes: attributes })
  end

  it 'leaves properties other than the attributes to the default comparison' do
    expect(provider.insync?(context, 'npm', :ensure, is, { ensure: 'present' })).to be_nil
  end

  it 'is in sync when the manifest sets a part of what Nexus returns' do
    expect(insync('online' => true, 'storage' => { 'blobStoreName' => 'npm' })).to be(true)
  end

  it 'ignores the fields Nexus does not return' do
    expect(insync('online' => true, 'npm' => { 'removeQuarantined' => false }, 'routingRuleName' => nil)).to be(true)
  end

  it 'reports an undef value where Nexus has one, so a removed setting is cleared' do
    expect(insync('proxy' => { 'preserveEncodedCharacters' => nil })).to be(false)
  end

  it 'reports a different value' do
    expect(insync('storage' => { 'writePolicy' => 'DENY' })).to be(false)
  end

  it 'compares lists whole' do
    expect(insync('cleanup' => { 'policyNames' => [] })).to be(false)
    expect(insync('cleanup' => { 'policyNames' => ['unused'] })).to be(true)
    expect(insync('group' => { 'memberNames' => ['b', 'a'] })).to be(false)
  end

  it 'compares the cleanup policies in any order, which Nexus returns in its own' do
    is[:attributes]['cleanup'] = { 'policyNames' => ['b-policy', 'c-policy', 'a-policy'] }
    expect(insync('cleanup' => { 'policyNames' => ['c-policy', 'a-policy', 'b-policy'] })).to be(true)
    expect(insync('cleanup' => { 'policyNames' => ['c-policy', 'a-policy'] })).to be(false)
  end

  it 'never compares the secrets, which Nexus does not return' do
    expect(provider.insync?(context, 'npm', :secrets, is, { secrets: { 'x' => 'y' } })).to be(true)
  end

  it 'sends the secrets merged into the attributes' do
    expect(transport).to receive(:post_request).with(
      context, 'repositories/raw/proxy',
      { 'httpClient' => { 'authentication' => { 'type' => 'username', 'username' => 'reader', 'password' => 'secret' } }, :name => 'files' }
    ).and_return(response({}))
    provider.create(context, 'files', {
                      format: 'raw', type: 'proxy',
                      attributes: { 'httpClient' => { 'authentication' => { 'type' => 'username', 'username' => 'reader', 'password' => nil } } },
                      secrets: Puppet::Pops::Types::PSensitiveType::Sensitive.new({ 'httpClient' => { 'authentication' => { 'password' => 'secret' } } }),
                    })
  end

  it 'reports a hash where Nexus returns a scalar' do
    expect(insync('online' => { 'value' => true })).to be(false)
  end
end
