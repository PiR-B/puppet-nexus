# frozen_string_literal: true

require 'fileutils'
require 'puppet/transport/nexus_rest_api'
require 'puppet/resource_api/simple_provider'
require_relative '../../../puppet_x/nexus/device'

# Implementation for the nexus_secrets_key type using the Resource API.
#
# The rest api accepts a re-encryption with a key it knows (202, a task is submitted), refuses one it
# does not know (400) and one while another runs (409). It says nothing of the task once submitted
# (its outcome is in the Nexus log only): the key re-encrypted with is recorded in a file of
# Puppet's state directory.
class Puppet::Provider::NexusSecretsKey::NexusSecretsKey < Puppet::ResourceApi::SimpleProvider
  # Puppet loads a provider file more than once: each constant is assigned once
  ENDPOINT = 'secrets/encryption/re-encrypt' unless const_defined?(:ENDPOINT, false)
  # Seconds between two tries while Nexus does not answer or does not know the key yet
  INTERVAL = 5 unless const_defined?(:INTERVAL, false)
  # How long the read waits for Nexus to answer (it may restart after a change of the key file)
  WAIT = 300 unless const_defined?(:WAIT, false)
  # The answers that may change while Nexus starts: the key not loaded yet (400), a re-encryption
  # already running (409), a server error
  RETRIED = [400, 409].freeze unless const_defined?(:RETRIED, false)

  # The key re-encrypted with and its digest, from the record. A change of the key file restarts
  # Nexus, also when the id stays: wait for Nexus to answer, read-only, so that the rest api
  # resources after this one do not find it starting.
  def get(context, names = nil)
    wait_for_nexus(context)
    recorded, digest = recorded_key
    return [] if recorded.nil?
    return [] unless names.nil? || names.empty? || names.include?(recorded)

    [{ name: recorded, ensure: 'present', key_digest: digest && Puppet::Pops::Types::PSensitiveType::Sensitive.new(digest) }]
  end

  # The digest is compared by value, Sensitive or not
  def insync?(_context, _name, property_name, is_hash, should_hash)
    return nil unless property_name == :key_digest

    unwrap(is_hash[:key_digest]) == unwrap(should_hash[:key_digest])
  end

  # Ask Nexus to encrypt its secrets again with the key, until it knows the key or the time is out
  def create(context, name, should)
    deadline = Time.now + (should[:timeout] || WAIT)
    loop do
      res = reencrypt(context, name)
      break if res&.success?
      raise Puppet::ResourceError, res.body if res && !retried?(res)
      raise Puppet::ResourceError, (res ? res.body : "Nexus did not answer about the key #{name}: #{@last_error}") if Time.now >= deadline

      context.debug("Nexus does not know the key #{name} yet, or re-encrypts already: asking again in #{INTERVAL} seconds")
      pause(INTERVAL)
    end

    write_record(name, should[:key_digest])
  end

  # The same id with another digest is another key: the secrets stored with the first one can no
  # longer be read. This is found once Nexus has the key file, so it is reported, not prevented.
  # A record without a digest (made before digests were recorded) gets one.
  def update(_context, name, should)
    recorded, digest = recorded_key
    unless digest.nil? || should[:key_digest].nil? || digest == unwrap(should[:key_digest])
      raise Puppet::ResourceError, "the key #{name} is not the one the secrets were encrypted with: put its value back, " \
                                   'or give the new key another key_id'
    end

    write_record(recorded || name, should[:key_digest])
  end

  # Nexus has nothing to delete: the record is removed
  def delete(_context, name)
    File.delete(record) if recorded_key[0] == name
  end

  private

  def record
    File.join(Puppet[:vardir], 'nexus', 'secrets_key')
  end

  # The id and the digest of the key the secrets were re-encrypted with
  def recorded_key
    lines = File.exist?(record) ? File.read(record).split("\n").map(&:strip).reject(&:empty?) : []
    [lines[0], lines[1]]
  end

  # The record holds a digest of the key: readable by its owner only
  def write_record(name, digest)
    FileUtils.mkdir_p(File.dirname(record))
    File.write(record, [name, unwrap(digest)].compact.join("\n") + "\n", perm: 0o600)
    File.chmod(0o600, record)
  end

  def unwrap(value)
    value.respond_to?(:unwrap) ? value.unwrap : value
  end

  def retried?(res)
    RETRIED.include?(res.code) || res.code >= 500
  end

  # Make the device known; without one there is nothing to wait for or to ask
  def device(context)
    @nexus_device ||= PuppetX::Nexus::Device.inject
    raise Puppet::ResourceError, 'no device configured for the rest api of Nexus' unless @nexus_device

    context.transport
  end

  # Wait until Nexus answers, up to WAIT seconds; never fails
  def wait_for_nexus(context)
    deadline = Time.now + WAIT
    loop do
      begin
        # Any answer will do: Nexus is up (a refused login is for the other resources to report)
        return if device(context).get_request(context, 'status')
      rescue Puppet::ResourceError, Puppet::Transport::NexusRestApi::AuthenticationError
        return
      rescue StandardError => e
        context.debug("Nexus does not answer yet: #{e.message}")
      end
      return if Time.now >= deadline

      pause(INTERVAL)
    end
  end

  # The answer of the rest api, nil while Nexus does not answer (as when it restarts)
  def reencrypt(context, name)
    device(context).put_request(context, ENDPOINT, { 'secretKeyId' => name })
  rescue Puppet::ResourceError, Puppet::Transport::NexusRestApi::AuthenticationError
    raise
  rescue StandardError => e
    @last_error = e.message
    context.debug("Nexus does not answer yet: #{e.message}")
    nil
  end

  def pause(seconds)
    Kernel.sleep(seconds)
  end
end
