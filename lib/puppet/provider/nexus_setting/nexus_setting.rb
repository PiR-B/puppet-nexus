# frozen_string_literal: true

require 'puppet/resource_api/simple_provider'
require_relative '../../../puppet_x/nexus/device'
require_relative '../../../puppet_x/nexus/sent_secrets'

# Implementation for the nexus_setting type using the Resource API.
class Puppet::Provider::NexusSetting::NexusSetting < Puppet::ResourceApi::SimpleProvider
  # The connection to the rest api is set up at the first read or change
  prepend PuppetX::Nexus::Device

  # Return requested setting as resources
  def get(context, names = nil)
    names.map do |name|
      res = context.transport.get_request(context, name)

      raise Puppet::ResourceError, res.body unless res.success?

      settings = Puppet::Util::Json.load(res.body)
      {
        ensure: 'present',
        name: name,
        attributes: settings
      }
    end
  end

  # Nexus never returns the secrets: they are compared with the ones last sent (see
  # PuppetX::Nexus::SentSecrets). In the attributes, an empty string equals null (older Nexus versions
  # return an unset text as '', newer ones as null), and the unordered lists are compared in any
  # order. Every other property gets the default comparison (nil).
  def insync?(_context, name, property_name, is_hash, should_hash)
    return PuppetX::Nexus::SentSecrets.insync?('nexus_setting', name, should_hash[:secrets]) if property_name == :secrets
    return nil unless property_name == :attributes && should_hash[:attributes].is_a?(Hash)

    unordered = should_hash[:unordered] || []
    normalized(is_hash[:attributes], unordered) == normalized(should_hash[:attributes], unordered)
  end

  # Creation - not supported
  def create(context, _name, _should)
    context.debug('Creation not supported.')
  end

  # Update the settings, with the secrets
  def update(context, name, should)
    secrets = should[:secrets].respond_to?(:unwrap) ? should[:secrets].unwrap : should[:secrets]
    res = context.transport.put_request(context, name, secrets.nil? ? should[:attributes] : deep_merge(should[:attributes], secrets))

    raise Puppet::ResourceError, res.body unless res.success?

    PuppetX::Nexus::SentSecrets.sent('nexus_setting', name, should[:secrets])
  end

  # Deletion - not supported
  def delete(context, _name)
    context.debug('Delete not supported.')
  end

  private

  def deep_merge(attributes, secrets)
    attributes.merge(secrets) do |_key, value, secret|
      (value.is_a?(Hash) && secret.is_a?(Hash)) ? deep_merge(value, secret) : secret
    end
  end

  # The attributes as compared: '' read as nil at any depth, the unordered lists (top level) sorted
  def normalized(attributes, keys)
    return attributes unless attributes.is_a?(Hash)

    attributes.to_h do |key, value|
      value = nil if value == ''
      value = value.sort_by(&:to_s) if keys.include?(key) && value.is_a?(Array)
      value = normalized(value, []) if value.is_a?(Hash)
      [key, value]
    end
  end
end
