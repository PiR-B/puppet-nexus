# frozen_string_literal: true

require 'erb'
require 'puppet/resource_api/simple_provider'
require_relative '../../../puppet_x/nexus/device'
require_relative '../../../puppet_x/nexus/insync'

# Implementation for the nexus_content_selector type using the Resource API.
class Puppet::Provider::NexusContentSelector::NexusContentSelector < Puppet::ResourceApi::SimpleProvider
  # Puppet loads a provider file more than once: each constant is assigned once
  ENDPOINT = 'security/content-selectors' unless const_defined?(:ENDPOINT, false)

  # The connection to the rest api is set up at the first read or change
  prepend PuppetX::Nexus::Device

  # Return the requested content selectors as resources
  def get(context, names = nil)
    res = context.transport.get_request(context, ENDPOINT)

    raise Puppet::ResourceError, res.body unless res.success?

    Puppet::Util::Json.load(res.body).map { |selector|
      next unless names.nil? || names.empty? || names.include?(selector['name'])

      {
        name: selector['name'],
        ensure: 'present',
        description: empty_as_nil(selector['description']),
        expression: selector['expression'],
      }
    }.compact
  end

  # The rest api keeps an empty description as an empty string
  def canonicalize(_context, resources)
    resources.each do |resource|
      resource[:description] = empty_as_nil(resource[:description]) if resource.key?(:description)
    end
  end

  # A removed attribute is reported on ensure (see PuppetX::Nexus::Insync); every other property
  # gets the default comparison (nil).
  def insync?(_context, _name, property_name, is_hash, should_hash)
    PuppetX::Nexus::Insync.removed(property_name, is_hash, should_hash, [:description], [:description, :expression])
  end

  def create(context, name, should)
    res = context.transport.post_request(context, ENDPOINT, body(should).merge('name' => name))

    raise Puppet::ResourceError, res.body unless res.success?
  end

  # The rest api replaces the description and the expression; the name cannot change
  def update(context, name, should)
    res = context.transport.put_request(context, path(name), body(should))

    raise Puppet::ResourceError, res.body unless res.success?
  end

  def delete(context, name)
    res = context.transport.delete_request(context, path(name))

    raise Puppet::ResourceError, res.body unless res.success?
  end

  private

  def body(should)
    { 'description' => should[:description], 'expression' => should[:expression] }
  end

  def path(name)
    "#{ENDPOINT}/#{ERB::Util.url_encode(name)}"
  end

  def empty_as_nil(value)
    (value == '') ? nil : value
  end
end
