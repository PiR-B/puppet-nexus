# frozen_string_literal: true

require 'spec_helper'

ensure_module_defined('Puppet::Provider::NexusRoutingRule')
require 'puppet/provider/nexus_routing_rule/nexus_routing_rule'

RSpec.describe Puppet::Provider::NexusRoutingRule::NexusRoutingRule do
  include ProviderHelpers

  subject(:provider) { described_class.new }

  let(:rules) do
    [
      { 'name' => 'github', 'description' => 'Two projects', 'mode' => 'ALLOW', 'matchers' => ['^/a/.*', '^/b/.*'] },
      { 'name' => 'other', 'description' => '', 'mode' => 'BLOCK', 'matchers' => ['^/x/.*'] },
    ]
  end

  before(:each) do
    allow(transport).to receive(:get_request).with(context, 'routing-rules').and_return(response(rules))
  end

  it 'reads the requested rules, the mode in lower case and an empty description as undef' do
    expect(provider.get(context, ['other'])).to eq([{ name: 'other', ensure: 'present', description: nil, mode: 'block', matchers: ['^/x/.*'] }])
    expect(provider.get(context).map { |rule| rule[:name] }).to eq(['github', 'other'])
  end

  it 'fails when the rest api fails' do
    allow(transport).to receive(:get_request).with(context, 'routing-rules').and_return(response('boom', success: false))
    expect { provider.get(context) }.to raise_error(Puppet::ResourceError, 'boom')
  end

  it 'lists every rule for an empty list of names, as puppet resource asks' do
    expect(provider.get(context, []).map { |rule| rule[:name] }).to eq(['github', 'other'])
  end

  it 'creates a rule with the mode in upper case and an empty description, which Nexus requires' do
    expect(transport).to receive(:post_request).with(
      context, 'routing-rules', { 'name' => 'github', 'description' => '', 'mode' => 'ALLOW', 'matchers' => ['^/a/.*'] }
    ).and_return(response({}))
    provider.create(context, 'github', { mode: 'allow', matchers: ['^/a/.*'] })
  end

  it 'updates a rule at its url encoded name, with its own name so that it is not renamed' do
    expect(transport).to receive(:put_request).with(
      context, 'routing-rules/git%20hub', { 'name' => 'git hub', 'description' => 'd', 'mode' => 'BLOCK', 'matchers' => ['^/b/.*'] }
    ).and_return(response({}))
    provider.update(context, 'git hub', { description: 'd', mode: 'block', matchers: ['^/b/.*'] })
  end

  it 'fails with what Nexus refuses' do
    allow(transport).to receive(:delete_request).with(context, 'routing-rules/github').and_return(response('in use', success: false))
    expect { provider.delete(context, 'github') }.to raise_error(Puppet::ResourceError, 'in use')
  end

  it 'reports a description removed from the manifest' do
    is = { ensure: 'present', description: 'd', mode: 'allow', matchers: ['^/a/.*'] }
    expect(provider.insync?(context, 'r', :ensure, is, { ensure: 'present', mode: 'allow', matchers: ['^/a/.*'] })).to eq([false, 'no longer set: description'])
    expect(provider.insync?(context, 'r', :ensure, is.merge(description: nil), { ensure: 'present', mode: 'allow' })).to be_nil
    expect(provider.insync?(context, 'r', :mode, is, { ensure: 'present', mode: 'block' })).to be_nil
  end
end
