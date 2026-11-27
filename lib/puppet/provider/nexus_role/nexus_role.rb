# frozen_string_literal: true

require 'puppet/resource_api/simple_provider'
require_relative '../../../puppet_x/nexus/device'

# Implementation for the nexus_role type using the Resource API.
class Puppet::Provider::NexusRole::NexusRole < Puppet::ResourceApi::SimpleProvider
  # The connection to the rest api is set up at the first read or change
  prepend PuppetX::Nexus::Device

  # convert keys of the given hash to snake_case
  def keys_to_snake_case(hash)
    hash.transform_keys do |key|
      key.gsub(%r{([A-Z]+)([A-Z][a-z])}, '\1_\2')
         .gsub(%r{([a-z\d])([A-Z])}, '\1_\2')
         .downcase
         .to_sym
    end
  end

  # convert keys of the given hash to camelCase
  def keys_to_camelcase(hash)
    hash.transform_keys do |key|
      key.to_s
         .gsub(%r{(?:_+)([a-z])}) { Regexp.last_match(1).upcase }
         .gsub(%r{(\A|\s)([A-Z])}) { Regexp.last_match(1) + Regexp.last_match(2).downcase }
         .to_sym
    end
  end

  # Return the roles of Nexus as resources. Only its own roles (source default): Nexus also lists
  # the groups of an LDAP server as roles of source LDAP, and the role that grants a group its
  # privileges has the group's name as id.
  def get(context)
    res = context.transport.get_request(context, 'security/roles?source=default')
    raise Puppet::ResourceError, res.body unless res.success?
    roles = Puppet::Util::Json.load(res.body).map do |role|
      keys_to_snake_case(role.merge({ 'ensure' => 'present' }))
    end
    canonicalize(context, roles)
  end

  # Nexus returns the privileges and the roles in an order of its own: compare them in any order
  def canonicalize(_context, resources)
    resources.each do |resource|
      [:privileges, :roles].each do |attribute|
        resource[attribute] = resource[attribute].sort if resource[attribute].is_a?(Array)
      end
    end
  end

  # Creates new role if they not exist yet
  def create(context, name, should)
    should[:name] = name
    res = context.transport.post_request(context, 'security/roles', should)
    raise Puppet::ResourceError, res.body unless res.success?
  end

  # Update already existing role
  def update(context, name, should)
    should[:name] = name
    should[:id] = name
    res = context.transport.put_request(context, "security/roles/#{name}", keys_to_camelcase(should))
    raise Puppet::ResourceError, res.body unless res.success?
  end

  # Delete existing role if they set to absent
  def delete(context, name)
    res = context.transport.delete_request(context, "security/roles/#{name}")
    raise Puppet::ResourceError, res.body unless res.success?
  end
end
