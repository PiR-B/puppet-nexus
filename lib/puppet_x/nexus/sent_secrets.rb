# frozen_string_literal: true

require 'fileutils'
require 'openssl'
require 'securerandom'

# The namespace of the helpers of Puppet modules
module PuppetX; end

# The helpers of this module
module PuppetX::Nexus; end

# The secrets Nexus does not return (a bind password, the password of a remote, a key) cannot be
# compared with the ones Nexus holds. What can be compared is what this module sent last: after each
# successful change, a keyed digest (HMAC-SHA256) of the secrets sent is recorded per resource, never
# the secrets themselves, in a file of Puppet's state directory readable by its owner only. Secrets
# that differ from the ones last sent are out of sync, and so are secrets with no record yet (a resource
# made before this record existed, or by another means): they are sent once.
#
# The record cannot tell a secret changed in the web interface: the module sends a secret again when
# the manifest's value changes, not when the one Nexus holds does.
module PuppetX::Nexus::SentSecrets
  # The change messages, which never hold a value
  CHANGED = 'changed (it differs from the one last sent)' unless const_defined?(:CHANGED, false)
  UNRECORDED = 'sent again (no record of the one last sent)' unless const_defined?(:UNRECORDED, false)

  # Whether the secrets of the manifest are the ones last sent for this resource: true, or false with
  # the change message. Secrets left out of the manifest are not managed: in sync.
  def self.insync?(kind, name, secrets)
    return true if secrets.nil?

    data = load
    recorded = data['sent'][entry(kind, name)]
    return [false, UNRECORDED] if recorded.nil? || data['key'].nil?
    return true if same?(recorded, digest(data['key'], secrets))

    [false, CHANGED]
  end

  # Record the secrets just sent to Nexus for this resource; none (nil) forgets the record
  def self.sent(kind, name, secrets)
    data = load
    if secrets.nil?
      return unless data['sent'].key?(entry(kind, name))

      data['sent'].delete(entry(kind, name))
    else
      data['key'] ||= SecureRandom.hex(32)
      data['sent'][entry(kind, name)] = digest(data['key'], secrets)
    end
    save(data)
  end

  # Forget the record of a resource removed from Nexus
  def self.forget(kind, name)
    sent(kind, name, nil)
  end

  # The record: Puppet's state directory, as for the key the secrets of Nexus are encrypted with
  def self.path
    File.join(Puppet[:vardir], 'nexus', 'sent_secrets.json')
  end

  def self.entry(kind, name)
    "#{kind}/#{name}"
  end

  # The digest of the secrets in a canonical form: Sensitive values unwrapped at any depth, hash keys as
  # strings and sorted, so that the same secrets give the same digest from one run to the next
  def self.digest(key, secrets)
    OpenSSL::HMAC.hexdigest('SHA256', [key].pack('H*'), Puppet::Util::Json.dump(canonical(secrets)))
  end

  def self.canonical(value)
    value = value.unwrap if value.respond_to?(:unwrap)
    case value
    when Hash
      value.map { |k, v| [k.to_s, canonical(v)] }.sort_by(&:first)
    when Array
      value.map { |v| canonical(v) }
    when Symbol
      value.to_s
    else
      value
    end
  end

  # Compare two digests in a time that does not depend on where they differ
  def self.same?(left, right)
    return false unless left.is_a?(String) && right.is_a?(String) && left.bytesize == right.bytesize

    left.bytes.zip(right.bytes).reduce(0) { |diff, (a, b)| diff | (a ^ b) }.zero?
  end

  # The record as stored; an unreadable or a damaged one counts as empty (every secret is sent once)
  def self.load
    data = File.exist?(path) ? Puppet::Util::Json.load(File.read(path)) : {}
    data = {} unless data.is_a?(Hash)
    data['sent'] = {} unless data['sent'].is_a?(Hash)
    data
  rescue StandardError => e
    Puppet.debug("nexus: the record of the secrets sent cannot be read (#{e.class}): every secret is sent again")
    { 'sent' => {} }
  end

  # Written whole, readable by its owner only
  def self.save(data)
    FileUtils.mkdir_p(File.dirname(path))
    Puppet::Util.replace_file(path, 0o600) { |file| file.write(Puppet::Util::Json.dump(data)) }
    File.chmod(0o600, path)
  end
end
