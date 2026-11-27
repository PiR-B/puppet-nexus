# frozen_string_literal: true

require 'puppet/resource_api/simple_provider'
require_relative '../../../puppet_x/nexus/device'

# Implementation for the nexus_eula type using the Resource API.
#
# The rest api returns the status with the text of the disclaimer; the acceptance sends the
# disclaimer back with accepted set to true.
class Puppet::Provider::NexusEula::NexusEula < Puppet::ResourceApi::SimpleProvider
  # Puppet loads a provider file more than once: each constant is assigned once
  ENDPOINT = 'system/eula' unless const_defined?(:ENDPOINT, false)

  # The connection to the rest api is set up at the first read or change
  prepend PuppetX::Nexus::Device

  # A Nexus without the endpoint (404) has no agreement to accept: it reads as accepted
  def get(context, names = nil)
    status = eula(context)
    ((names.nil? || names.empty?) ? ['community'] : names).map { |name| { name: name, ensure: 'present', accepted: status['accepted'] == true } }
  end

  # The agreement cannot be removed: ensure is never compared. Every other property gets the default
  # comparison (nil).
  def insync?(_context, _name, property_name, _is_hash, should_hash)
    return true if property_name == :ensure || should_hash[:ensure].to_s == 'absent'
    raise Puppet::ResourceError, 'accepted => false is not managed: Puppet only gives the agreement' if property_name == :accepted && should_hash[:accepted] == false

    nil
  end

  def create(context, name, should)
    update(context, name, should)
  end

  def update(context, _name, should)
    raise Puppet::ResourceError, 'accepted => false is not managed: Puppet only gives the agreement' unless should[:accepted] == true

    status = eula(context)
    return if status['missing']

    res = context.transport.post_request(context, ENDPOINT, { 'accepted' => should[:accepted], 'disclaimer' => status['disclaimer'] })

    raise Puppet::ResourceError, res.body unless res.success?
  end

  def delete(context, _name)
    context.debug('Deletion not supported.')
  end

  private

  # The status of the agreement, { 'accepted' => true, 'missing' => true } without the endpoint
  def eula(context)
    res = context.transport.get_request(context, ENDPOINT)
    if res.code == 404
      context.debug('No end user license agreement to accept')
      return { 'accepted' => true, 'missing' => true }
    end

    raise Puppet::ResourceError, res.body unless res.success?

    Puppet::Util::Json.load(res.body)
  end
end
