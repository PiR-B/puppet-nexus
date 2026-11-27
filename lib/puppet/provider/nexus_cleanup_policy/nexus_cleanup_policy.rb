# frozen_string_literal: true

require 'erb'
require 'puppet/resource_api/simple_provider'
require_relative '../../../puppet_x/nexus/device'
require_relative '../../../puppet_x/nexus/insync'

# Implementation for the nexus_cleanup_policy type using the Resource API.
#
# The pro edition of Nexus has a public cleanup policy rest api (v1/cleanup-policies). The
# community edition has none: its web interface uses internal/cleanup-policies, which takes and
# returns the same fields. The public endpoint is used when it answers, the internal one otherwise.
class Puppet::Provider::NexusCleanupPolicy::NexusCleanupPolicy < Puppet::ResourceApi::SimpleProvider
  # Puppet loads a provider file more than once: each constant is assigned once
  ENDPOINT = 'cleanup-policies' unless const_defined?(:ENDPOINT, false)

  # Resource attribute => field of the rest api
  unless const_defined?(:FIELDS, false)
    FIELDS = {
      notes: 'notes',
      last_blob_updated: 'criteriaLastBlobUpdated',
      last_downloaded: 'criteriaLastDownloaded',
      release_type: 'criteriaReleaseType',
      asset_regex: 'criteriaAssetRegex',
      retain: 'retain',
      sort_by: 'sortBy',
    }.freeze
  end

  # The connection to the rest api is set up at the first read or change
  prepend PuppetX::Nexus::Device

  # Return the requested cleanup policies as resources
  def get(context, names = nil)
    res = context.transport.get_request(context, ENDPOINT, api: api(context))

    raise Puppet::ResourceError, res.body unless res.success?

    Puppet::Util::Json.load(res.body).map { |policy|
      next unless names.nil? || names.empty? || names.include?(policy['name'])

      resource = {
        name: policy['name'],
        ensure: 'present',
        format: policy['format'],
      }
      FIELDS.each { |attribute, field| resource[attribute] = (policy[field] == '') ? nil : policy[field] }
      resource
    }.compact
  end

  # A removed attribute is reported on ensure (see PuppetX::Nexus::Insync); every other property
  # gets the default comparison (nil).
  def insync?(_context, _name, property_name, is_hash, should_hash)
    PuppetX::Nexus::Insync.removed(property_name, is_hash, should_hash, FIELDS.keys, [:format] + FIELDS.keys)
  end

  def create(context, name, should)
    res = context.transport.post_request(context, ENDPOINT, body(name, should), api: api(context))

    raise Puppet::ResourceError, res.body unless res.success?
  end

  def update(context, name, should)
    res = context.transport.put_request(context, "#{ENDPOINT}/#{ERB::Util.url_encode(name)}", body(name, should), api: api(context))

    raise Puppet::ResourceError, res.body unless res.success?
  end

  def delete(context, name)
    res = context.transport.delete_request(context, "#{ENDPOINT}/#{ERB::Util.url_encode(name)}", api: api(context))

    raise Puppet::ResourceError, res.body unless res.success?
  end

  private

  # The whole policy: a field the manifest does not set is sent as null, which clears it.
  def body(name, should)
    FIELDS.each_with_object('name' => name, 'format' => should[:format]) do |(attribute, field), body|
      body[field] = should[attribute]
    end
  end

  # Only a missing public endpoint (404) means the community edition
  def api(context)
    @api ||= (context.transport.get_request(context, ENDPOINT).code == 404) ? 'internal' : 'v1'
  end
end
