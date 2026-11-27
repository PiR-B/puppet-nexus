# frozen_string_literal: true

require 'puppet/resource_api/simple_provider'
require_relative '../../../puppet_x/nexus/device'

# Implementation for the nexus_repository type using the Resource API.
class Puppet::Provider::NexusRepository::NexusRepository < Puppet::ResourceApi::SimpleProvider
  # The connection to the rest api is set up at the first read or change
  prepend PuppetX::Nexus::Device

  # Return requested repositories as resources
  def get(context, names = nil)
    res = context.transport.get_request(context, 'repositories')

    raise Puppet::ResourceError, res.body unless res.success?

    Puppet::Util::Json.load(res.body).map { |repo|
      next unless names.nil? || names.empty? || names.include?(repo['name']) # only query asked repository

      real_format = case repo['format']
                    when 'maven2'
                      'maven'
                    else
                      repo['format']
                    end

      res = context.transport.get_request(context, "repositories/#{real_format}/#{repo['type']}/#{repo['name']}")

      next unless res.success? # skip unsupported repository types

      attributes = Puppet::Util::Json.load(res.body)

      # Remove static elements as we can't change them without recreation of the resource
      attributes.delete('format')
      attributes.delete('name')
      attributes.delete('type')
      attributes.delete('url')

      {
        name: repo['name'],
        ensure: 'present',
        format: real_format,
        type: repo['type'],
        attributes: attributes
      }
    }.compact
  end

  # Compare only what the manifest sets: a field the rest api does not return (unknown to this
  # Nexus version, or never returned) is skipped.
  # Every other property gets the default comparison (nil).
  def insync?(context, _name, property_name, is_hash, should_hash)
    # Nexus does not return the secrets, like the password of the remote
    return true if property_name == :secrets
    return nil unless property_name == :attributes

    context.debug('Checking whether attributes are out of sync')
    subset?(policies_sorted(stringify_keys(should_hash[:attributes])), policies_sorted(stringify_keys(is_hash[:attributes])))
  end

  # Nexus returns the cleanup policies of a repository in an order of its own
  def policies_sorted(attributes)
    names = (attributes.is_a?(Hash) && attributes['cleanup'].is_a?(Hash)) ? attributes['cleanup']['policyNames'] : nil
    return attributes unless names.is_a?(Array)

    attributes.merge('cleanup' => attributes['cleanup'].merge('policyNames' => names.sort))
  end

  def subset?(should, is)
    return should == is unless should.is_a?(Hash)
    return false unless is.is_a?(Hash)

    should.all? do |key, value|
      !is.key?(key) || subset?(value, is[key])
    end
  end

  def stringify_keys(obj)
    case obj
    when Hash
      obj.each_with_object({}) { |(key, value), result| result[key.to_s] = stringify_keys(value) }
    when Array
      obj.map { |e| stringify_keys(e) }
    else
      obj
    end
  end

  # Create repositories not yet existing in nexus repository manager
  def create(context, name, should)
    attributes = with_secrets(should)
    attributes[:name] = name
    res = context.transport.post_request(context, "repositories/#{should[:format]}/#{should[:type]}", attributes)

    raise Puppet::ResourceError, res.body unless res.success?
  end

  # Update repository settings on existing repository
  def update(context, name, should)
    attributes = with_secrets(should)
    attributes[:name] = name
    res = context.transport.put_request(context, "repositories/#{should[:format]}/#{should[:type]}/#{name}", attributes)

    case should[:type]
    when 'group'
      context.transport.post_request(context, "repositories/#{name}/invalidate-cache", '')
    when 'hosted'
      context.transport.post_request(context, "repositories/#{name}/rebuild-index", '')
    when 'proxy'
      context.transport.post_request(context, "repositories/#{name}/invalidate-cache", '')
      context.transport.post_request(context, "repositories/#{name}/rebuild-index", '')
    end

    raise Puppet::ResourceError, res.body unless res.success?
  end

  # Delete repository which is set to absent
  def delete(context, name)
    res = context.transport.delete_request(context, "repositories/#{name}")

    raise Puppet::ResourceError, res.body unless res.success?
  end

  private

  # The attributes, with the secrets merged into them (nested hashes too)
  def with_secrets(should)
    secrets = should[:secrets].respond_to?(:unwrap) ? should[:secrets].unwrap : should[:secrets]
    secrets.nil? ? should[:attributes].dup : deep_merge(stringify_keys(should[:attributes]), stringify_keys(secrets))
  end

  def deep_merge(attributes, secrets)
    attributes.merge(secrets) do |_key, value, secret|
      (value.is_a?(Hash) && secret.is_a?(Hash)) ? deep_merge(value, secret) : secret
    end
  end
end
