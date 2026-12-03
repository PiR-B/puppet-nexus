# frozen_string_literal: true

require 'erb'
require 'puppet/resource_api/simple_provider'
require_relative '../../../puppet_x/nexus/device'
require_relative '../../../puppet_x/nexus/insync'
require_relative '../../../puppet_x/nexus/sent_secrets'

# Implementation for the nexus_ldap_server type using the Resource API.
class Puppet::Provider::NexusLdapServer::NexusLdapServer < Puppet::ResourceApi::SimpleProvider
  # Puppet loads a provider file more than once: each constant is assigned once
  ENDPOINT = 'security/ldap' unless const_defined?(:ENDPOINT, false)

  # Resource attribute => field of the rest api
  unless const_defined?(:FIELDS, false)
    FIELDS = {
      protocol: 'protocol',
      use_trust_store: 'useTrustStore',
      host: 'host',
      port: 'port',
      search_base: 'searchBase',
      auth_scheme: 'authScheme',
      auth_realm: 'authRealm',
      auth_username: 'authUsername',
      connection_timeout_seconds: 'connectionTimeoutSeconds',
      connection_retry_delay_seconds: 'connectionRetryDelaySeconds',
      max_incidents_count: 'maxIncidentsCount',
      user_base_dn: 'userBaseDn',
      user_subtree: 'userSubtree',
      user_object_class: 'userObjectClass',
      user_ldap_filter: 'userLdapFilter',
      user_id_attribute: 'userIdAttribute',
      user_real_name_attribute: 'userRealNameAttribute',
      user_email_address_attribute: 'userEmailAddressAttribute',
      user_password_attribute: 'userPasswordAttribute',
      ldap_groups_as_roles: 'ldapGroupsAsRoles',
      group_type: 'groupType',
      group_base_dn: 'groupBaseDn',
      group_subtree: 'groupSubtree',
      group_object_class: 'groupObjectClass',
      group_id_attribute: 'groupIdAttribute',
      group_member_attribute: 'groupMemberAttribute',
      group_member_format: 'groupMemberFormat',
      user_member_of_attribute: 'userMemberOfAttribute',
    }.freeze
  end

  # Returned in upper case by the rest api
  LOWER_CASE = [:protocol, :group_type].freeze unless const_defined?(:LOWER_CASE, false)

  # The connection to the rest api is set up at the first read or change
  prepend PuppetX::Nexus::Device

  # Return the requested LDAP servers as resources
  def get(context, names = nil)
    servers(context).map { |server|
      next unless names.nil? || names.empty? || names.include?(server['name'])

      resource = { name: server['name'], ensure: 'present' }
      FIELDS.each { |attribute, field| resource[attribute] = normalize(attribute, server[field]) }
      resource
    }.compact
  end

  # The rest api returns an empty string as null and some values in upper case
  def canonicalize(_context, resources)
    resources.each do |resource|
      FIELDS.each_key { |attribute| resource[attribute] = normalize(attribute, resource[attribute]) if resource.key?(attribute) }
    end
  end

  def normalize(attribute, value)
    return nil if value == ''
    return value.downcase if LOWER_CASE.include?(attribute) && value.is_a?(String)

    value
  end

  # Nexus does not return the bind password: it is compared with the one last sent (see
  # PuppetX::Nexus::SentSecrets). A removed attribute is reported on ensure (see PuppetX::Nexus::Insync);
  # every other property gets the default comparison (nil).
  def insync?(_context, name, property_name, is_hash, should_hash)
    return PuppetX::Nexus::SentSecrets.insync?('nexus_ldap_server', name, should_hash[:auth_password]) if property_name == :auth_password

    PuppetX::Nexus::Insync.removed(property_name, is_hash, should_hash, FIELDS.keys, FIELDS.keys)
  end

  def create(context, name, should)
    res = context.transport.post_request(context, ENDPOINT, body(name, should))

    raise Puppet::ResourceError, res.body unless res.success?

    PuppetX::Nexus::SentSecrets.sent('nexus_ldap_server', name, should[:auth_password])
  end

  # The rest api needs the id of the server and the bind password again
  def update(context, name, should)
    server = servers(context).find { |s| s['name'] == name }
    raise Puppet::ResourceError, "LDAP server #{name} not found" if server.nil?

    res = context.transport.put_request(context, "#{ENDPOINT}/#{ERB::Util.url_encode(name)}", body(name, should).merge('id' => server['id']))

    raise Puppet::ResourceError, res.body unless res.success?

    PuppetX::Nexus::SentSecrets.sent('nexus_ldap_server', name, should[:auth_password])
  end

  def delete(context, name)
    res = context.transport.delete_request(context, "#{ENDPOINT}/#{ERB::Util.url_encode(name)}")

    raise Puppet::ResourceError, res.body unless res.success?

    PuppetX::Nexus::SentSecrets.forget('nexus_ldap_server', name)
  end

  private

  def servers(context)
    res = context.transport.get_request(context, ENDPOINT)

    raise Puppet::ResourceError, res.body unless res.success?

    Puppet::Util::Json.load(res.body)
  end

  def body(name, should)
    body = FIELDS.each_with_object('name' => name) do |(attribute, field), result|
      value = should[attribute]
      result[field] = (LOWER_CASE.include?(attribute) && value.is_a?(String)) ? value.upcase : value
    end
    password = should[:auth_password]
    body['authPassword'] = password.respond_to?(:unwrap) ? password.unwrap : password
    body
  end
end
