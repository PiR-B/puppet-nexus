# frozen_string_literal: true

require 'puppet/resource_api/simple_provider'
require_relative '../../../puppet_x/nexus/device'
require_relative '../../../puppet_x/nexus/sent_secrets'

# Implementation for the nexus_blobstore type using the Resource API.
class Puppet::Provider::NexusBlobstore::NexusBlobstore < Puppet::ResourceApi::SimpleProvider
  # The connection to the rest api is set up at the first read or change
  prepend PuppetX::Nexus::Device

  # Return requested blobstores as resources
  def get(context, names = nil)
    res = context.transport.get_request(context, 'blobstores')

    raise Puppet::ResourceError, res.body unless res.success?

    Puppet::Util::Json.load(res.body).map { |blobstore|
      next unless names.nil? || names.empty? || names.include?(blobstore['name'])

      type = blobstore['type'].downcase # API returns 'File' instead of 'file'
      res = context.transport.get_request(context, "blobstores/#{type}/#{blobstore['name']}")

      next unless res.success? # skip unsupported blobstore types

      attributes = Puppet::Util::Json.load(res.body)
      {
        name: blobstore['name'],
        ensure: 'present',
        type: type,
        attributes: attributes
      }
    }.compact
  end

  # Create blobstores not yet existing in nexus repository manager
  def create(context, name, should)
    attributes = with_secrets(should)
    attributes['name'] = name
    res = context.transport.post_request(context, "blobstores/#{should[:type]}", attributes)

    raise Puppet::ResourceError, res.body unless res.success?

    PuppetX::Nexus::SentSecrets.sent('nexus_blobstore', name, should[:secrets])
  end

  # Update blobstore settings on existing blobstore
  def update(context, name, should)
    res = context.transport.put_request(context, "blobstores/#{should[:type]}/#{name}", with_secrets(should))

    raise Puppet::ResourceError, res.body unless res.success?

    PuppetX::Nexus::SentSecrets.sent('nexus_blobstore', name, should[:secrets])
  end

  # Delete blobstore which is set to absent
  def delete(context, name)
    res = context.transport.delete_request(context, "blobstores/#{name}")

    raise Puppet::ResourceError, res.body unless res.success?

    PuppetX::Nexus::SentSecrets.forget('nexus_blobstore', name)
  end

  def canonicalize(_context, resources)
    resources.each do |resource|
      resource[:attributes] = deep_sort(resource[:attributes]) unless resource[:attributes].nil?
    end
  end

  # Compare only what the manifest sets: a field the rest api does not return (a credential like
  # an S3 secret access key or an Azure account key) is skipped. Nexus does not return the secrets:
  # they are compared with the ones last sent (see PuppetX::Nexus::SentSecrets). Every other property
  # gets the default comparison (nil), ensure included.
  def insync?(context, name, property_name, is_hash, should_hash)
    return PuppetX::Nexus::SentSecrets.insync?('nexus_blobstore', name, should_hash[:secrets]) if property_name == :secrets
    return nil unless property_name == :attributes

    context.debug('Checking whether attributes are out of sync')
    is_attrs = stringify_keys(is_hash[:attributes])
    should_attrs = stringify_keys(should_hash[:attributes])
    should_attrs = should_attrs.merge('path' => is_attrs['path']) if same_path?(is_attrs, should_attrs)
    subset?(should_attrs, is_attrs)
  end

  def subset?(should, is)
    return should == is unless should.is_a?(Hash)
    return false unless is.is_a?(Hash)

    should.all? { |key, value| !is.key?(key) || subset?(value, is[key]) }
  end

  # Nexus returns the path of a file blobstore inside its own blobs directory relative to
  # that directory: '/data/blobs/name' given in the manifest is returned as 'name'. The data
  # directory is not known here, so any absolute path ending in /blobs/name matches 'name'.
  def same_path?(is_attrs, should_attrs)
    return false unless is_attrs.is_a?(Hash) && should_attrs.is_a?(Hash)

    is_path = is_attrs['path']
    should_path = should_attrs['path']
    return false unless is_path.is_a?(String) && should_path.is_a?(String)

    !is_path.start_with?('/') && should_path.end_with?("/blobs/#{is_path}")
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

  def deep_sort(obj)
    case obj
    when Hash
      obj.keys.sort.each_with_object({}) do |key, sorted|
        sorted[key] = deep_sort(obj[key])
      end
    when Array
      obj.map { |e| deep_sort(e) }
    else
      obj
    end
  end

  private

  # The attributes, with the secrets merged into them (nested hashes too)
  def with_secrets(should)
    secrets = should[:secrets].respond_to?(:unwrap) ? should[:secrets].unwrap : should[:secrets]
    attributes = stringify_keys(should[:attributes])
    secrets.nil? ? attributes : deep_merge(attributes, stringify_keys(secrets))
  end

  def deep_merge(attributes, secrets)
    attributes.merge(secrets) do |_key, value, secret|
      (value.is_a?(Hash) && secret.is_a?(Hash)) ? deep_merge(value, secret) : secret
    end
  end
end
