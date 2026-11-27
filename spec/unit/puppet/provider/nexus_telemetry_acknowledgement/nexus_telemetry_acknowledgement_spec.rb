# frozen_string_literal: true

require 'spec_helper'

ensure_module_defined('Puppet::Provider::NexusTelemetryAcknowledgement')
require 'puppet/provider/nexus_telemetry_acknowledgement/nexus_telemetry_acknowledgement'

RSpec.describe Puppet::Provider::NexusTelemetryAcknowledgement::NexusTelemetryAcknowledgement do
  include ProviderHelpers

  subject(:provider) { described_class.new }

  let(:endpoint) { 'system/mandatory-telemetry-acknowledgement' }

  it 'reads whether the telemetry is acknowledged' do
    allow(transport).to receive(:get_request).with(context, endpoint).and_return(response({ 'acknowledgement' => false }))
    expect(provider.get(context, ['mandatory'])).to eq([{ name: 'mandatory', ensure: 'present', acknowledged: false }])
    expect(provider.get(context, [])).to eq([{ name: 'mandatory', ensure: 'present', acknowledged: false }])
  end

  it 'reads a Nexus without it (404) as acknowledged and posts nothing to it' do
    allow(transport).to receive(:get_request).with(context, endpoint).and_return(response('', success: false, code: 404))
    expect(provider.get(context, ['mandatory'])).to eq([{ name: 'mandatory', ensure: 'present', acknowledged: true }])
    expect(transport).not_to receive(:post_request)
    provider.update(context, 'mandatory', { acknowledged: true })
  end

  it 'fails on another error' do
    allow(transport).to receive(:get_request).with(context, endpoint).and_return(response('boom', success: false))
    expect { provider.get(context, ['mandatory']) }.to raise_error(Puppet::ResourceError, 'boom')
  end

  it 'records the acknowledgement' do
    allow(transport).to receive(:get_request).with(context, endpoint).and_return(response({ 'acknowledgement' => false }))
    expect(transport).to receive(:post_request).with(context, endpoint, { 'acknowledgement' => true }).and_return(response({}))
    provider.update(context, 'mandatory', { acknowledged: true })
  end

  it 'never compares ensure: absent changes nothing' do
    expect(provider.insync?(context, 'mandatory', :ensure, { ensure: 'present' }, { ensure: 'absent' })).to be(true)
  end

  it 'refuses to take the acknowledgement back' do
    expect(transport).not_to receive(:post_request)
    expect { provider.update(context, 'mandatory', { acknowledged: false }) }.to raise_error(Puppet::ResourceError, %r{acknowledged => false is not managed})
  end

  it 'refuses false while comparing, in a real run and in noop alike, whatever Nexus has' do
    expect { provider.insync?(context, 'mandatory', :acknowledged, { acknowledged: false }, { ensure: 'present', acknowledged: false }) }
      .to raise_error(Puppet::ResourceError, %r{acknowledged => false is not managed})
  end
end
