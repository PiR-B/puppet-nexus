# frozen_string_literal: true

require 'spec_helper'

ensure_module_defined('Puppet::Provider::NexusEula')
require 'puppet/provider/nexus_eula/nexus_eula'

RSpec.describe Puppet::Provider::NexusEula::NexusEula do
  include ProviderHelpers

  subject(:provider) { described_class.new }

  let(:disclaimer) { 'Use of the community edition is governed by the end user license agreement.' }

  def eula(accepted)
    allow(transport).to receive(:get_request).with(context, 'system/eula').and_return(response({ 'accepted' => accepted, 'disclaimer' => disclaimer }))
  end

  it 'reads whether the agreement is accepted' do
    eula(false)
    expect(provider.get(context, ['community'])).to eq([{ name: 'community', ensure: 'present', accepted: false }])
  end

  it 'reads a Nexus without the agreement (404) as accepted' do
    allow(transport).to receive(:get_request).with(context, 'system/eula').and_return(response('', success: false, code: 404))
    expect(provider.get(context, ['community'])).to eq([{ name: 'community', ensure: 'present', accepted: true }])
  end

  it 'fails on another error' do
    allow(transport).to receive(:get_request).with(context, 'system/eula').and_return(response('boom', success: false))
    expect { provider.get(context, ['community']) }.to raise_error(Puppet::ResourceError, 'boom')
  end

  it 'reads the agreement for an empty list of names, as puppet resource asks' do
    eula(true)
    expect(provider.get(context, [])).to eq([{ name: 'community', ensure: 'present', accepted: true }])
  end

  it 'accepts the agreement by sending its disclaimer back' do
    eula(false)
    expect(transport).to receive(:post_request).with(context, 'system/eula', { 'accepted' => true, 'disclaimer' => disclaimer }).and_return(response({}))
    provider.update(context, 'community', { accepted: true })
  end

  it 'posts nothing to a Nexus without the agreement' do
    allow(transport).to receive(:get_request).with(context, 'system/eula').and_return(response('', success: false, code: 404))
    expect(transport).not_to receive(:post_request)
    provider.update(context, 'community', { accepted: true })
  end

  it 'never compares ensure: absent changes nothing' do
    expect(provider.insync?(context, 'community', :ensure, { ensure: 'present' }, { ensure: 'absent' })).to be(true)
  end

  it 'refuses to decline the agreement' do
    expect(transport).not_to receive(:post_request)
    expect { provider.update(context, 'community', { accepted: false }) }.to raise_error(Puppet::ResourceError, %r{accepted => false is not managed})
  end

  it 'refuses false while comparing, in a real run and in noop alike, whatever Nexus has' do
    expect { provider.insync?(context, 'community', :accepted, { accepted: false }, { ensure: 'present', accepted: false }) }
      .to raise_error(Puppet::ResourceError, %r{accepted => false is not managed})
  end
end
