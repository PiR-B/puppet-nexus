# frozen_string_literal: true

require 'fileutils'
require 'tmpdir'
require 'puppet/util/network_device/config'
require 'puppet/resource_api'

# Shared setup for the provider unit tests: a provider talking to a transport double, never to Nexus.
module ProviderHelpers
  # A rest api answer
  def response(body, success: true, code: success ? 200 : 500)
    instance_double(Puppet::HTTP::Response, success?: success, code: code, body: body.is_a?(String) ? body : Puppet::Util::Json.dump(body))
  end

  def self.included(base)
    base.let(:transport) { double('transport') } # rubocop:disable RSpec/VerifiedDoubles
    base.let(:context) { double('context', transport: transport, err: nil, debug: nil, warning: nil) } # rubocop:disable RSpec/VerifiedDoubles

    # Puppet's state directory of each test, where the providers record the secrets they send
    base.let(:state_directory) { Dir.mktmpdir }

    base.before(:each) do
      allow(Puppet::Util::NetworkDevice::Config).to receive(:devices).and_return('localhost_nexus_rest_api' => { 'url' => 'file:///nonexistent' })
      allow(Puppet::ResourceApi::Transport).to receive(:inject_device)
      Puppet[:vardir] = state_directory
    end

    base.after(:each) { FileUtils.rm_rf(state_directory) }
  end
end
