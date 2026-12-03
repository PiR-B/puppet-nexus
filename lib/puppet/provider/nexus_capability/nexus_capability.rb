# frozen_string_literal: true

require 'erb'
require 'puppet/resource_api/simple_provider'
require_relative '../../../puppet_x/nexus/device'
require_relative '../../../puppet_x/nexus/insync'
require_relative '../../../puppet_x/nexus/sent_secrets'

# Implementation for the nexus_capability type using the Resource API.
#
# Nexus identifies a capability by a generated id; the resource finds it by its type.
class Puppet::Provider::NexusCapability::NexusCapability < Puppet::ResourceApi::SimpleProvider
  # Puppet loads a provider file more than once: each constant is assigned once
  ENDPOINT = 'capabilities' unless const_defined?(:ENDPOINT, false)
  # What Nexus returns for a password property
  PLACEHOLDER = '#~NXRM~PLACEHOLDER~PASSWORD~#' unless const_defined?(:PLACEHOLDER, false)
  # The types of which there may be many, managed by their own type
  MANY = { 'webhook.repository' => 'nexus_repository_webhook' }.freeze unless const_defined?(:MANY, false)

  # The connection to the rest api is set up at the first read or change
  prepend PuppetX::Nexus::Device

  # Return the requested capabilities as resources, the first one of each type
  def get(context, names = nil)
    capabilities(context).uniq { |capability| capability['type'] }.map { |capability|
      next unless names.nil? || names.empty? || names.include?(capability['type'])

      {
        name: capability['type'],
        ensure: 'present',
        enabled: capability['enabled'],
        notes: (capability['notes'] == '') ? nil : capability['notes'],
        properties: stringify(capability['properties']),
      }
    }.compact
  end

  # Nexus keeps every property as a string, and an empty note as an empty string
  def canonicalize(_context, resources)
    resources.each do |resource|
      resource[:properties] = stringify(resource[:properties]) if resource.key?(:properties)
      resource[:notes] = nil if resource[:notes] == ''
    end
  end

  # Nexus returns the secrets masked: they are compared with the ones last sent (see
  # PuppetX::Nexus::SentSecrets). The password properties Nexus returns masked are held by Nexus: they
  # are left out of the comparison of the properties. A removed attribute is reported on ensure (see
  # PuppetX::Nexus::Insync); every other property gets the default comparison (nil).
  def insync?(_context, name, property_name, is_hash, should_hash)
    return PuppetX::Nexus::SentSecrets.insync?('nexus_capability', name, should_hash[:secrets]) if property_name == :secrets
    return unmasked(should_hash[:properties], is_hash[:properties]) == unmasked(is_hash[:properties], is_hash[:properties]) if property_name == :properties

    PuppetX::Nexus::Insync.removed(property_name, is_hash, should_hash, [:notes], [:enabled, :notes, :properties])
  end

  def create(context, name, should)
    refuse_many(name)
    res = context.transport.post_request(context, ENDPOINT, body(name, should))

    raise Puppet::ResourceError, res.body unless res.success?

    PuppetX::Nexus::SentSecrets.sent('nexus_capability', name, should[:secrets])
  end

  # The rest api replaces the whole capability: a password property Nexus holds that neither the
  # properties nor the secrets give is sent back masked, which keeps it
  def update(context, name, should)
    refuse_many(name)
    capability = current(context, name)
    held = (capability['properties'] || {}).select { |_key, value| value == PLACEHOLDER }
    request = body(name, should)
    request['properties'] = held.merge(request['properties'])
    res = context.transport.put_request(context, "#{ENDPOINT}/#{ERB::Util.url_encode(capability['id'])}", request)

    raise Puppet::ResourceError, res.body unless res.success?

    PuppetX::Nexus::SentSecrets.sent('nexus_capability', name, should[:secrets])
  end

  def delete(context, name)
    res = context.transport.delete_request(context, "#{ENDPOINT}/#{ERB::Util.url_encode(current(context, name)['id'])}")

    raise Puppet::ResourceError, res.body unless res.success?

    PuppetX::Nexus::SentSecrets.forget('nexus_capability', name)
  end

  private

  def capabilities(context)
    res = context.transport.get_request(context, ENDPOINT)

    raise Puppet::ResourceError, res.body unless res.success?

    Puppet::Util::Json.load(res.body).reject { |capability| MANY.key?(capability['type']) }
  end

  def refuse_many(name)
    raise Puppet::ResourceError, "use #{MANY[name]} for #{name}" if MANY.key?(name)
  end

  def current(context, name)
    capability = capabilities(context).find { |c| c['type'] == name }
    raise Puppet::ResourceError, "capability #{name} not found" if capability.nil?

    capability
  end

  def body(name, should)
    secrets = should[:secrets].respond_to?(:unwrap) ? should[:secrets].unwrap : should[:secrets]
    { 'type' => name, 'enabled' => should[:enabled], 'notes' => should[:notes], 'properties' => stringify(should[:properties]).merge(stringify(secrets)) }
  end

  # The properties but those Nexus returns masked
  def unmasked(properties, current)
    stringify(properties).reject { |key, _| (current || {})[key] == PLACEHOLDER }
  end

  def stringify(properties)
    (properties || {}).to_h { |key, value| [key.to_s, value.to_s] }
  end
end
