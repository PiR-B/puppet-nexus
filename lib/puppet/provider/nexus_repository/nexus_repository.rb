# frozen_string_literal: true

require 'puppet/resource_api/simple_provider'
require_relative '../../../puppet_x/nexus/device'
require_relative '../../../puppet_x/nexus/sent_secrets'

# Implementation for the nexus_repository type using the Resource API.
class Puppet::Provider::NexusRepository::NexusRepository < Puppet::ResourceApi::SimpleProvider
  # The connection to the rest api is set up at the first read or change
  prepend PuppetX::Nexus::Device

  # The signing key of these formats: Nexus returns the private key (a hosted apt repository too, a
  # proxy returns null), never the passphrase
  SIGNING = { 'alpine' => 'alpineSigning', 'apt' => 'aptSigning', 'terraform' => 'terraformSigning' }.freeze unless const_defined?(:SIGNING, false)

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

      resource = {
        name: repo['name'],
        ensure: 'present',
        format: real_format,
        type: repo['type'],
        attributes: attributes
      }
      # The private key is kept out of the attributes, which Puppet shows: only compared, as a secret
      if SIGNING.key?(real_format) && attributes.key?(SIGNING[real_format])
        signing = attributes.delete(SIGNING[real_format])
        keypair = signing.is_a?(Hash) ? signing['keypair'] : nil
        resource[:secrets] = Puppet::Pops::Types::PSensitiveType::Sensitive.new({ SIGNING[real_format] => { 'keypair' => keypair } })
      end
      resource
    }.compact
  end

  # Compare only what the manifest sets: a field the rest api does not return (unknown to this
  # Nexus version, or never returned) is skipped.
  # Nexus does not return the secrets (like the password of the remote): they are compared with the
  # ones last sent (see PuppetX::Nexus::SentSecrets), and the signing key of an alpine, an apt or a
  # terraform repository also with the one Nexus holds (see signing_insync?).
  # Every other property gets the default comparison (nil).
  def insync?(context, name, property_name, is_hash, should_hash)
    if property_name == :secrets
      return [false, 'the signing key differs from the one Nexus holds'] unless signing_insync?(is_hash, should_hash)

      return PuppetX::Nexus::SentSecrets.insync?('nexus_repository', name, should_hash[:secrets])
    end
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

  # The signing key Nexus holds is compared with the one of the manifest (none clears it); the
  # passphrase, which Nexus does not return, is not compared. A repository whose answer has no
  # signing field at all (a Nexus version that does not return it) has no secrets to compare: in sync.
  # Secrets without the signing block (only the password of the remote, say) leave the key unmanaged:
  # in sync. A signing block without a key removes the key Nexus holds.
  def signing_insync?(is_hash, should_hash)
    block = SIGNING[is_hash[:format].to_s]
    return true unless block && is_hash.key?(:secrets)

    should = should_hash[:secrets]
    should = should.unwrap if should.respond_to?(:unwrap)
    return true unless should.is_a?(Hash) && stringify_keys(should).key?(block)

    signing_keypair(is_hash[:secrets], block) == signing_keypair(should_hash[:secrets], block)
  end

  # The keypair of the signing block, from secrets given as Sensitive or as a plain hash
  def signing_keypair(secrets, block)
    secrets = secrets.unwrap if secrets.respond_to?(:unwrap)
    signing = secrets.is_a?(Hash) ? stringify_keys(secrets)[block] : nil
    signing.is_a?(Hash) ? signing['keypair'] : nil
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

    PuppetX::Nexus::SentSecrets.sent('nexus_repository', name, should[:secrets])
  end

  # The repository as Nexus has it, for update: whether its attributes change or only its secrets
  def set(context, changes)
    @current = changes.transform_values { |change| change[:is] }
    super
  ensure
    @current = nil
  end

  # Update repository settings on existing repository, then, once Nexus took the change, have a group
  # or a proxy forget what it cached and, when the attributes changed (not the secrets alone), a hosted
  # or a proxy repository rebuild its search index
  def update(context, name, should)
    attributes = with_secrets(should)
    attributes[:name] = name
    res = context.transport.put_request(context, "repositories/#{should[:format]}/#{should[:type]}/#{name}", attributes)

    raise Puppet::ResourceError, res.body unless res.success?

    PuppetX::Nexus::SentSecrets.sent('nexus_repository', name, should[:secrets])

    follow_up(context, name, 'invalidate-cache') if ['group', 'proxy'].include?(should[:type].to_s)
    follow_up(context, name, 'rebuild-index') if ['hosted', 'proxy'].include?(should[:type].to_s) && attributes_changed?(name, should)
  end

  # Delete repository which is set to absent
  def delete(context, name)
    res = context.transport.delete_request(context, "repositories/#{name}")

    raise Puppet::ResourceError, res.body unless res.success?

    PuppetX::Nexus::SentSecrets.forget('nexus_repository', name)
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

  # Whether the attributes the manifest sets differ from the ones Nexus had before the update; unknown
  # (update called on its own) counts as changed
  def attributes_changed?(name, should)
    is = @current && @current[name]
    return true unless is.is_a?(Hash) && is[:attributes].is_a?(Hash)

    !subset?(policies_sorted(stringify_keys(should[:attributes])), policies_sorted(stringify_keys(is[:attributes])))
  end

  # A follow-up Nexus refuses (a task already running, a format without a search index) does not undo
  # the change it follows: it is a warning
  def follow_up(context, name, action)
    res = context.transport.post_request(context, "repositories/#{name}/#{action}", '')
    context.warning(name, "#{action} refused by Nexus (#{res.code}): #{res.body}") unless res.success?
  end
end
