# frozen_string_literal: true

require 'erb'
require 'puppet/resource_api/simple_provider'
require_relative '../../../puppet_x/nexus/device'
require_relative '../../../puppet_x/nexus/insync'

# Implementation for the nexus_routing_rule type using the Resource API.
class Puppet::Provider::NexusRoutingRule::NexusRoutingRule < Puppet::ResourceApi::SimpleProvider
  # Puppet loads a provider file more than once: each constant is assigned once
  ENDPOINT = 'routing-rules' unless const_defined?(:ENDPOINT, false)

  # The connection to the rest api is set up at the first read or change
  prepend PuppetX::Nexus::Device

  # Return the requested routing rules as resources
  def get(context, names = nil)
    res = context.transport.get_request(context, ENDPOINT)

    raise Puppet::ResourceError, res.body unless res.success?

    Puppet::Util::Json.load(res.body).map { |rule|
      next unless names.nil? || names.empty? || names.include?(rule['name'])

      {
        name: rule['name'],
        ensure: 'present',
        description: empty_as_nil(rule['description']),
        mode: rule['mode'].to_s.downcase,
        matchers: rule['matchers'],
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
    PuppetX::Nexus::Insync.removed(property_name, is_hash, should_hash, [:description], [:description, :mode, :matchers])
  end

  def create(context, name, should)
    res = context.transport.post_request(context, ENDPOINT, body(name, should))

    raise Puppet::ResourceError, res.body unless res.success?
  end

  # The name is sent too: a different one would rename the rule
  def update(context, name, should)
    res = context.transport.put_request(context, path(name), body(name, should))

    raise Puppet::ResourceError, res.body unless res.success?
  end

  def delete(context, name)
    res = context.transport.delete_request(context, path(name))

    raise Puppet::ResourceError, res.body unless res.success?
  end

  private

  # Nexus requires a description, an empty one when there is none
  def body(name, should)
    { 'name' => name, 'description' => should[:description] || '', 'mode' => should[:mode].to_s.upcase, 'matchers' => should[:matchers] }
  end

  def path(name)
    "#{ENDPOINT}/#{ERB::Util.url_encode(name)}"
  end

  def empty_as_nil(value)
    (value == '') ? nil : value
  end
end
