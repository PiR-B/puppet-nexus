# frozen_string_literal: true

require 'spec_helper'

ensure_module_defined('Puppet::Provider::NexusContentSelector')
require 'puppet/provider/nexus_content_selector/nexus_content_selector'

RSpec.describe Puppet::Provider::NexusContentSelector::NexusContentSelector do
  include ProviderHelpers

  subject(:provider) { described_class.new }

  let(:selectors) do
    [
      { 'name' => 'team-images', 'type' => 'csel', 'description' => 'The images of the team', 'expression' => 'path =^ "/v2/team/"' },
      { 'name' => 'other', 'type' => 'csel', 'description' => '', 'expression' => 'format == "raw"' },
    ]
  end

  before(:each) do
    allow(transport).to receive(:get_request).with(context, 'security/content-selectors').and_return(response(selectors))
  end

  it 'reads the requested selectors, an empty description as undef' do
    expect(provider.get(context, ['other'])).to eq([{ name: 'other', ensure: 'present', description: nil, expression: 'format == "raw"' }])
    expect(provider.get(context).map { |selector| selector[:name] }).to eq(['team-images', 'other'])
  end

  it 'fails when the rest api fails' do
    allow(transport).to receive(:get_request).with(context, 'security/content-selectors').and_return(response('boom', success: false))
    expect { provider.get(context) }.to raise_error(Puppet::ResourceError, 'boom')
  end

  it 'lists every selector for an empty list of names, as puppet resource asks' do
    expect(provider.get(context, []).map { |selector| selector[:name] }).to eq(['team-images', 'other'])
  end

  it 'creates a selector with its name' do
    expect(transport).to receive(:post_request).with(
      context, 'security/content-selectors', { 'name' => 'team-images', 'description' => nil, 'expression' => 'path =^ "/v2/team/"' }
    ).and_return(response({}))
    provider.create(context, 'team-images', { expression: 'path =^ "/v2/team/"' })
  end

  it 'updates the description and the expression at the url encoded name' do
    expect(transport).to receive(:put_request).with(
      context, 'security/content-selectors/team%20images', { 'description' => 'd', 'expression' => 'format == "raw"' }
    ).and_return(response({}))
    provider.update(context, 'team images', { description: 'd', expression: 'format == "raw"' })
  end

  it 'deletes the selector at the url encoded name' do
    expect(transport).to receive(:delete_request).with(context, 'security/content-selectors/team%20images').and_return(response(''))
    provider.delete(context, 'team images')
  end

  it 'fails with what Nexus refuses' do
    allow(transport).to receive(:delete_request).with(context, 'security/content-selectors/team-images').and_return(response('in use', success: false))
    expect { provider.delete(context, 'team-images') }.to raise_error(Puppet::ResourceError, 'in use')
  end

  it 'canonicalizes an empty description to undef' do
    expect(provider.canonicalize(context, [{ name: 'a', description: '' }])).to eq([{ name: 'a', description: nil }])
  end

  it 'reports a description removed from the manifest' do
    is = { ensure: 'present', description: 'd', expression: 'x' }
    expect(provider.insync?(context, 'a', :ensure, is, { ensure: 'present', expression: 'x' })).to eq([false, 'no longer set: description'])
    expect(provider.insync?(context, 'a', :ensure, is.merge(description: nil), { ensure: 'present', expression: 'x' })).to be_nil
    expect(provider.insync?(context, 'a', :expression, is, { ensure: 'present', expression: 'y' })).to be_nil
  end
end
