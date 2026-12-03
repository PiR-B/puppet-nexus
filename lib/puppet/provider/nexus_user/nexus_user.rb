# frozen_string_literal: true

require 'erb'
require 'puppet/resource_api/simple_provider'
require_relative '../../../puppet_x/nexus/device'

# Implementation for the nexus_user type using the Resource API.
class Puppet::Provider::NexusUser::NexusUser < Puppet::ResourceApi::SimpleProvider
  # The connection to the rest api is set up at the first read or change
  prepend PuppetX::Nexus::Device

  # Nexus does not return the password: it is in sync when the user can log in with it. A password
  # left out is not managed, and a user who cannot log in (disabled, locked, or to change the
  # password, as the manifest or else Nexus says) is not compared. The change is reported without
  # the value. External roles given to a local user are refused, also in a noop run. Every other
  # property gets the default comparison (nil).
  def insync?(context, name, property_name, is_hash, should_hash)
    refuse_external_roles(name, should_hash) if property_name == :external_roles
    return nil unless property_name == :password
    return true if should_hash[:password].nil? || !active?(should_hash, is_hash)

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

  # Return the users as resources: the local users of Nexus (source default). Listing every source
  # would query each external one (an LDAP server) at every run, and an external user may have the id
  # of a local one (an LDAP admin beside the local admin). A user asked for by name that is not a local
  # one is looked up by its id in every source (once per run and user, for the users of an external
  # source the catalog manages). A local user comes first.
  def get(context, names = nil)
    users = read_users(context, 'source=default')
    Array(names).each do |name|
      next if users.any? { |user| user[:user_id] == name }

      users += read_users(context, "userId=#{ERB::Util.url_encode(name)}").select { |user| user[:user_id] == name && !local?(user) }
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

  # The user as Nexus has it, for update: the attributes a manifest leaves out keep their value
  def set(context, changes)
    @current = changes.transform_values { |change| change[:is] }
    super
  ensure
    @current = nil
  end

  # Creates new user if they not exist yet: Nexus needs the password, the names and the email address,
  # the status (active unless the manifest says otherwise) and the roles (nx-anonymous unless given).
  # The rest api creates local users only: no external roles are sent
  def create(context, name, should)
    refuse_external_roles(name, should)
    missing = [:password, :first_name, :last_name, :email_address].select { |attribute| should[attribute].nil? }
    raise Puppet::ResourceError, "nexus_user[#{name}]: #{missing.join(', ')} required to create the user" unless missing.empty?

    user = should.compact.reject { |key, _| key == :external_roles }
    user = user.merge(password: unwrap(should[:password]), status: should[:status] || 'active', roles: should[:roles] || ['nx-anonymous'])
    res = context.transport.post_request(context, 'security/users', keys_to_camelcase(user))

    raise Puppet::ResourceError, res.body unless res.success?
  end

  # Update already existing user: the rest api takes the whole user, so the attributes the manifest
  # leaves out are sent as Nexus has them, and it changes the password on its own endpoint. A local
  # user is sent with no external roles, whatever Nexus returned
  def update(context, name, should)
    refuse_external_roles(name, should)
    current = current_user(context, name, should[:source] || 'default')
    # A local user whose id only a user of an external source has yet: made
    return create(context, name, should) if current.empty? && local?(should)

    current = current.reject { |key, _| [:ensure, :read_only].include?(key) }
    user = current.merge(should.compact)
    user[:external_roles] = [] if local?(user)
    res = context.transport.put_request(context, "security/users/#{name}", keys_to_camelcase(user.reject { |key, _| key == :password }))
    raise Puppet::ResourceError, res.body unless res.success?

    return if user[:password].nil? || !active?(user) || login?(context, name, user[:password])

    res = context.transport.put_request_text(context, "security/users/#{name}/change-password", unwrap(should[:password]))
    raise Puppet::ResourceError, res.body unless res.success?
  end

  # Delete existing user if they set to absent
  def delete(context, name)
    res = context.transport.delete_request(context, "security/users/#{name}")

    raise Puppet::ResourceError, res.body unless res.success?
  end

  private

  # Nexus (3.98.3) adds the external roles sent for a local user to its roles: they are refused
  def refuse_external_roles(name, should)
    return unless local?(should) && !Array(should[:external_roles]).empty?

    raise Puppet::ResourceError, "nexus_user[#{name}]: external_roles are read from an external source (like LDAP); " \
                                 'Nexus would add them to the roles of a local user (source default): give them in roles'
  end

  # Whether the user is a local one of Nexus, not one of an external source like LDAP
  def local?(user)
    (user[:source] || 'default').to_s == 'default'
  end

  # The user of that source, as a local user and an LDAP user may have the same id: as set found it,
  # else as Nexus has it now (update called on its own, or set found the user of another source)
  def current_user(context, name, source)
    found = @current && @current[name]
    return found if found.is_a?(Hash) && found[:ensure].to_s == 'present' && (found[:source] || 'default').to_s == source.to_s

    query = "source=#{ERB::Util.url_encode(source)}&userId=#{ERB::Util.url_encode(name)}"
    read_users(context, query).find { |user| user[:user_id] == name && user[:source].to_s == source.to_s } || {}
  end

  def read_users(context, query)
    res = context.transport.get_request(context, "security/users?#{query}")

    raise Puppet::ResourceError, res.body unless res.success?

    Puppet::Util::Json.load(res.body).map { |user| keys_to_snake_case(user.merge({ 'ensure' => 'present' })) }
  end

  # Whether the user can log in: the status of the manifest, else the one Nexus has
  def active?(should, current = {})
    (should[:status] || (current || {})[:status] || 'active').to_s == 'active'
  end

  def unwrap(password)
    password.respond_to?(:unwrap) ? password.unwrap : password
  end

  # Whether the user can log in with the password
  def login?(context, name, password)
    Puppet.runtime[:http].get(
      context.transport.build_uri('status'),
      options: context.transport.build_options([name, unwrap(password)]),
    ).success?
  end
end
