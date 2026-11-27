# frozen_string_literal: true

require 'puppet/resource_api/simple_provider'
require_relative '../../../puppet_x/nexus/device'

# Implementation for the nexus_user type using the Resource API.
class Puppet::Provider::NexusUser::NexusUser < Puppet::ResourceApi::SimpleProvider
  # The connection to the rest api is set up at the first read or change
  prepend PuppetX::Nexus::Device

  # Nexus does not return the password: it is in sync when the user can log in with it. A user who
  # cannot log in (disabled, locked, or to change the password) is not compared. The change is
  # reported without the value. Every other property gets the default comparison (nil).
  def insync?(context, name, property_name, _is_hash, should_hash)
    return nil unless property_name == :password
    return true unless active?(should_hash)

    context.debug("Checking whether #{property_name} is out of sync")
    login?(context, name, should_hash[:password]) || [false, 'password changed']
  end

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

  # Return all existing users as resources
  def get(context)
    res = context.transport.get_request(context, 'security/users')

    raise Puppet::ResourceError, res.body unless res.success?

    users = Puppet::Util::Json.load(res.body).map do |user|
      keys_to_snake_case(user.merge({ 'ensure' => 'present' }))
    end
    canonicalize(context, users)
  end

  # Nexus returns the roles in an order of its own: compare them in any order
  def canonicalize(_context, resources)
    resources.each do |resource|
      [:roles, :external_roles].each do |attribute|
        resource[attribute] = resource[attribute].sort if resource[attribute].is_a?(Array)
      end
    end
  end

  # Creates new user if they not exist yet
  def create(context, _name, should)
    res = context.transport.post_request(context, 'security/users', keys_to_camelcase(should.merge(password: unwrap(should[:password]))))

    raise Puppet::ResourceError, res.body unless res.success?
  end

  # Update already existing user: the rest api changes the password on its own endpoint
  def update(context, name, should)
    res = context.transport.put_request(context, "security/users/#{name}", keys_to_camelcase(should.reject { |key, _| key == :password }))
    raise Puppet::ResourceError, res.body unless res.success?

    return if should[:password].nil? || !active?(should) || login?(context, name, should[:password])

    res = context.transport.put_request_text(context, "security/users/#{name}/change-password", unwrap(should[:password]))
    raise Puppet::ResourceError, res.body unless res.success?
  end

  # Delete existing user if they set to absent
  def delete(context, name)
    res = context.transport.delete_request(context, "security/users/#{name}")

    raise Puppet::ResourceError, res.body unless res.success?
  end

  private

  def active?(should)
    (should[:status] || 'active').to_s == 'active'
  end

  def unwrap(password)
    password.respond_to?(:unwrap) ? password.unwrap : password
  end

  # Whether the user can log in with the password
  def login?(context, name, password)
    Puppet.runtime[:http].get(
      context.transport.build_uri('status'),
      options: { basic_auth: { user: name, password: unwrap(password) } },
    ).success?
  end
end
