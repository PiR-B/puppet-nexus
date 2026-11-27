# frozen_string_literal: true

require 'puppet/resource_api/simple_provider'
require_relative '../../../puppet_x/nexus/device'

# Implementation for the nexus_telemetry_acknowledgement type using the Resource API.
class Puppet::Provider::NexusTelemetryAcknowledgement::NexusTelemetryAcknowledgement < Puppet::ResourceApi::SimpleProvider
  # Puppet loads a provider file more than once: each constant is assigned once
  ENDPOINT = 'system/mandatory-telemetry-acknowledgement' unless const_defined?(:ENDPOINT, false)

  # The connection to the rest api is set up at the first read or change
  prepend PuppetX::Nexus::Device

  # A Nexus without the endpoint (404) has nothing to acknowledge: it reads as acknowledged
  def get(context, names = nil)
    acknowledged = acknowledged(context)
    ((names.nil? || names.empty?) ? ['mandatory'] : names).map { |name| { name: name, ensure: 'present', acknowledged: acknowledged != false } }
  end

  # The acknowledgement cannot be removed: ensure is never compared. Every other property gets the default
  # comparison (nil).
  def insync?(_context, _name, property_name, _is_hash, should_hash)
    return true if property_name == :ensure || should_hash[:ensure].to_s == 'absent'
    raise Puppet::ResourceError, 'acknowledged => false is not managed: Puppet only gives the acknowledgement' if property_name == :acknowledged && should_hash[:acknowledged] == false

    nil
  end

  def create(context, name, should)
    update(context, name, should)
  end

  def update(context, _name, should)
    raise Puppet::ResourceError, 'acknowledged => false is not managed: Puppet only gives the acknowledgement' unless should[:acknowledged] == true

    return if acknowledged(context).nil?

    res = context.transport.post_request(context, ENDPOINT, { 'acknowledgement' => should[:acknowledged] })

    raise Puppet::ResourceError, res.body unless res.success?
  end

  def delete(context, _name)
    context.debug('Deletion not supported.')
  end

  private

  # Whether the telemetry is acknowledged, nil without the endpoint
  def acknowledged(context)
    res = context.transport.get_request(context, ENDPOINT)
    if res.code == 404
      context.debug('No mandatory telemetry to acknowledge')
      return nil
    end

    raise Puppet::ResourceError, res.body unless res.success?

    Puppet::Util::Json.load(res.body)['acknowledgement'] == true
  end
end
