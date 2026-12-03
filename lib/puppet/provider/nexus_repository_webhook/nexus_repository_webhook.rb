# frozen_string_literal: true

require 'erb'
require 'puppet/resource_api/simple_provider'
require_relative '../../../puppet_x/nexus/device'
require_relative '../../../puppet_x/nexus/sent_secrets'

# Implementation for the nexus_repository_webhook type using the Resource API.
#
# A repository webhook is a capability of type webhook.repository; the resource finds it by its notes.
class Puppet::Provider::NexusRepositoryWebhook::NexusRepositoryWebhook < Puppet::ResourceApi::SimpleProvider
  # Puppet loads a provider file more than once: each constant is assigned once
  ENDPOINT = 'capabilities' unless const_defined?(:ENDPOINT, false)
  TYPE = 'webhook.repository' unless const_defined?(:TYPE, false)
  # What Nexus returns for the secret
  PLACEHOLDER = '#~NXRM~PLACEHOLDER~PASSWORD~#' unless const_defined?(:PLACEHOLDER, false)

  # The connection to the rest api is set up at the first read or change
  prepend PuppetX::Nexus::Device

  # Return the requested webhooks as resources: the repository webhooks that have notes
  def get(context, names = nil)
    webhooks(context).map { |webhook|
      name = webhook['notes']
      next if name.nil? || name.empty?
      next unless names.nil? || names.empty? || names.include?(name)

      properties = webhook['properties'] || {}
      {
        name: name,
        ensure: 'present',
        repository: properties['repository'],
        events: events(properties['names']),
        url: properties['url'],
        enabled: webhook['enabled'],
      }
    }.compact
  end

  # The events in any order
  def canonicalize(_context, resources)
    resources.each do |resource|
      resource[:events] = resource[:events].map(&:to_s).uniq.sort if resource[:events].is_a?(Array)
    end
  end

  # Nexus returns the secret masked: it is compared with the one last sent (see
  # PuppetX::Nexus::SentSecrets). Every other property gets the default comparison (nil).
  def insync?(_context, name, property_name, _is_hash, should_hash)
    return PuppetX::Nexus::SentSecrets.insync?('nexus_repository_webhook', name, should_hash[:secret]) if property_name == :secret

    nil
  end

  def create(context, name, should)
    res = context.transport.post_request(context, ENDPOINT, body(name, should, nil))

    raise Puppet::ResourceError, res.body unless res.success?

    PuppetX::Nexus::SentSecrets.sent('nexus_repository_webhook', name, should[:secret])
  end

  # The rest api replaces the whole capability: the secret Nexus holds is kept when none is given
  def update(context, name, should)
    webhook = current(context, name)
    res = context.transport.put_request(context, "#{ENDPOINT}/#{ERB::Util.url_encode(webhook['id'])}", body(name, should, webhook))

    raise Puppet::ResourceError, res.body unless res.success?

    PuppetX::Nexus::SentSecrets.sent('nexus_repository_webhook', name, should[:secret])
  end

  def delete(context, name)
    res = context.transport.delete_request(context, "#{ENDPOINT}/#{ERB::Util.url_encode(current(context, name)['id'])}")

    raise Puppet::ResourceError, res.body unless res.success?

    PuppetX::Nexus::SentSecrets.forget('nexus_repository_webhook', name)
  end

  private

  def webhooks(context)
    res = context.transport.get_request(context, ENDPOINT)

    raise Puppet::ResourceError, res.body unless res.success?

    Puppet::Util::Json.load(res.body).select { |capability| capability['type'] == TYPE }
  end

  def current(context, name)
    webhook = webhooks(context).find { |w| w['notes'] == name }
    raise Puppet::ResourceError, "webhook #{name} not found" if webhook.nil?

    webhook
  end

  def events(names)
    names.to_s.split(',').map(&:strip).reject(&:empty?).sort
  end

  def body(name, should, current)
    properties = { 'repository' => should[:repository], 'names' => Array(should[:events]).sort.join(','), 'url' => should[:url] }
    secret = should[:secret].respond_to?(:unwrap) ? should[:secret].unwrap : should[:secret]
    held = current && (current['properties'] || {})['secret'] == PLACEHOLDER
    if secret
      properties['secret'] = secret
    elsif held
      properties['secret'] = PLACEHOLDER
    end
    { 'type' => TYPE, 'enabled' => should[:enabled].nil? ? true : should[:enabled], 'notes' => name, 'properties' => properties }
  end
end
