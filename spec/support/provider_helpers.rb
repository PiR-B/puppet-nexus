# frozen_string_literal: true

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
    base.let(:context) { double('context', transport: transport, err: nil, debug: nil) } # rubocop:disable RSpec/VerifiedDoubles

    base.before(:each) do
      allow(Puppet::Util::NetworkDevice::Config).to receive(:devices).and_return('localhost_nexus_rest_api' => { 'url' => 'file:///nonexistent' })
      allow(Puppet::ResourceApi::Transport).to receive(:inject_device)
    end
  end
end
