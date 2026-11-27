# frozen_string_literal: true

require 'spec_helper'

ensure_module_defined('Puppet::Provider::NexusRole')
require 'puppet/provider/nexus_role/nexus_role'

describe PuppetX::Nexus::Device do
  let(:transport) { double('transport') } # rubocop:disable RSpec/VerifiedDoubles
  let(:context) { double('context', transport: transport, err: nil, debug: nil) } # rubocop:disable RSpec/VerifiedDoubles
  let(:config) { Puppet::Util::NetworkDevice::Config }

  before(:each) do
    allow(transport).to receive(:get_request).and_return(instance_double(Puppet::HTTP::Response, success?: true, code: 200, body: '[]'))
  end

  it 'reads no device configuration when a provider is built, as Puppet does with every resource of a catalog' do
    expect(config).not_to receive(:devices)
    Puppet::Provider::NexusRole::NexusRole.new
  end

  it 'makes the device known to the transport at the first read' do
    allow(config).to receive(:devices).and_return('localhost_nexus_rest_api' => { 'url' => 'file:///etc/puppetlabs/puppet/devices/nexus.conf' })
    expect(Puppet::ResourceApi::Transport).to receive(:inject_device).with('nexus_rest_api', 'file:///etc/puppetlabs/puppet/devices/nexus.conf')
    expect(Puppet::Provider::NexusRole::NexusRole.new.get(context)).to eq([])
  end

  it 'does not fail without a device configuration yet' do
    allow(config).to receive(:devices).and_return({})
    expect(Puppet::ResourceApi::Transport).not_to receive(:inject_device)
    expect { described_class.inject }.not_to raise_error
  end

  it 'makes the device known once per provider' do
    allow(config).to receive(:devices).and_return('localhost_nexus_rest_api' => { 'url' => 'file:///etc/puppetlabs/puppet/devices/nexus.conf' })
    expect(Puppet::ResourceApi::Transport).to receive(:inject_device).once
    provider = Puppet::Provider::NexusRole::NexusRole.new
    provider.get(context)
    provider.get(context)
  end

  it 'reuses the device a provider of the type made current' do
    allow(Puppet::Util::NetworkDevice).to receive(:current).and_return(double('device')) # rubocop:disable RSpec/VerifiedDoubles
    expect(Puppet::ResourceApi::Transport).not_to receive(:inject_device)
    Puppet::Provider::NexusRole::NexusRole.new.get(context)
  end

  context 'with a Nexus that starts' do
    before(:each) do
      allow(config).to receive(:devices).and_return('localhost_nexus_rest_api' => { 'url' => 'file:///etc/puppetlabs/puppet/devices/nexus.conf' })
      allow(Kernel).to receive(:sleep)
      described_class.instance_variable_set(:@gave_up_until, nil)
    end

    it 'waits for it to answer' do
      calls = 0
      allow(Puppet::ResourceApi::Transport).to receive(:inject_device) do
        calls += 1
        raise Errno::ECONNREFUSED if calls < 3
      end
      expect(described_class.inject).to be(true)
      expect(calls).to eq(3)
    end

    it 'does not wait on a refused login' do
      expect(Puppet::ResourceApi::Transport).to receive(:inject_device).once.and_raise(Puppet::Transport::NexusRestApi::AuthenticationError, 'authentication error')
      expect { described_class.inject }.to raise_error(Puppet::Transport::NexusRestApi::AuthenticationError)
    end

    it 'does not wait again for a while once a wait ran out' do
      stub_const('PuppetX::Nexus::Device::WAIT', 0)
      allow(Puppet::ResourceApi::Transport).to receive(:inject_device).and_raise(Errno::ECONNREFUSED)
      expect { described_class.inject }.to raise_error(Errno::ECONNREFUSED)
      expect(described_class.instance_variable_get(:@gave_up_until)).not_to be_nil
    end
  end
end
