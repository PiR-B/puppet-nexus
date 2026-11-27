# frozen_string_literal: true

require 'erb'
require 'puppet/resource_api/simple_provider'
require_relative '../../../puppet_x/nexus/device'
require_relative '../../../puppet_x/nexus/insync'

# Implementation for the nexus_privilege type using the Resource API.
#
# Each type of privilege has its own create and update endpoint (security/privileges/<type>), and
# they all share the read and delete endpoints (security/privileges).
class Puppet::Provider::NexusPrivilege::NexusPrivilege < Puppet::ResourceApi::SimpleProvider
  # Puppet loads a provider file more than once: each constant is assigned once
  ENDPOINT = 'security/privileges' unless const_defined?(:ENDPOINT, false)

  # Resource attribute => field of the rest api
  unless const_defined?(:FIELDS, false)
    FIELDS = {
      description: 'description',
      actions: 'actions',
      format: 'format',
      repository: 'repository',
      content_selector: 'contentSelector',
      domain: 'domain',
      script_name: 'scriptName',
      pattern: 'pattern',
    }.freeze
  end

  # The attributes each type of privilege takes (description aside), all of them required by Nexus
  unless const_defined?(:TYPE_ATTRIBUTES, false)
    TYPE_ATTRIBUTES = {
      'application' => [:actions, :domain],
      'repository-admin' => [:actions, :format, :repository],
      'repository-content-selector' => [:actions, :format, :repository, :content_selector],
      'repository-view' => [:actions, :format, :repository],
      'script' => [:actions, :script_name],
      'wildcard' => [:pattern],
    }.freeze
  end

  # The connection to the rest api is set up at the first read or change
  prepend PuppetX::Nexus::Device

  # Return the requested privileges as resources. Without names, the built-in (read-only) ones are left out.
  def get(context, names = nil)
    res = context.transport.get_request(context, ENDPOINT)

    raise Puppet::ResourceError, res.body unless res.success?

    Puppet::Util::Json.load(res.body).map { |privilege|
      next unless (names.nil? || names.empty?) ? !privilege['readOnly'] : names.include?(privilege['name'])

      resource = { name: privilege['name'], ensure: 'present', type: privilege['type'] }
      FIELDS.each { |attribute, field| resource[attribute] = normalize(attribute, privilege[field]) }
      resource
    }.compact
  end

  # The rest api returns the actions in upper case and in the order given, an empty description as
  # an empty string
  def canonicalize(_context, resources)
    resources.each do |resource|
      FIELDS.each_key { |attribute| resource[attribute] = normalize(attribute, resource[attribute]) if resource.key?(attribute) }
    end
  end

  def normalize(attribute, value)
    return nil if value == ''
    return value.map { |action| action.to_s.downcase }.uniq.sort if attribute == :actions && value.is_a?(Array)

    value
  end

  # A removed attribute is reported on ensure (see PuppetX::Nexus::Insync): the attributes of the
  # privilege's type only, those of another type go with the change of type, which the type property
  # reports. Every other property gets the default comparison (nil).
  def insync?(_context, _name, property_name, is_hash, should_hash)
    optional = [:description] + TYPE_ATTRIBUTES.fetch(should_hash[:type], [])
    PuppetX::Nexus::Insync.removed(property_name, is_hash, should_hash, optional, [:type] + FIELDS.keys)
  end

  def create(context, name, should)
    validate(should)

    res = context.transport.post_request(context, "#{ENDPOINT}/#{should[:type]}", body(name, should))

    raise Puppet::ResourceError, res.body unless res.success?
  end

  # Nexus cannot change the type of a privilege: a new type deletes it and creates it again
  def update(context, name, should)
    validate(should)

    current = get(context, [name]).first
    if current && current[:type] != should[:type]
      delete(context, name)
      return create(context, name, should)
    end

    res = context.transport.put_request(context, "#{ENDPOINT}/#{should[:type]}/#{ERB::Util.url_encode(name)}", body(name, should))

    raise Puppet::ResourceError, res.body unless res.success?
  end

  def delete(context, name)
    res = context.transport.delete_request(context, "#{ENDPOINT}/#{ERB::Util.url_encode(name)}")

    raise Puppet::ResourceError, res.body unless res.success?
  end

  private

  # Every attribute the type takes, and none it does not: Nexus would ignore the others silently
  def validate(should)
    type = should[:type]
    raise Puppet::ResourceError, 'type is required' if type.nil?

    expected = TYPE_ATTRIBUTES[type]
    missing = expected.select { |attribute| should[attribute].nil? }
    unexpected = (FIELDS.keys - expected - [:description]).reject { |attribute| should[attribute].nil? }
    raise Puppet::ResourceError, "type #{type} needs #{missing.join(', ')}" unless missing.empty?
    raise Puppet::ResourceError, "type #{type} does not take #{unexpected.join(', ')}" unless unexpected.empty?
  end

  def body(name, should)
    body = { 'name' => name, 'description' => should[:description] }
    TYPE_ATTRIBUTES[should[:type]].each_with_object(body) do |attribute, result|
      value = should[attribute]
      result[FIELDS[attribute]] = (attribute == :actions) ? value.map { |action| action.to_s.upcase } : value
    end
  end
end
