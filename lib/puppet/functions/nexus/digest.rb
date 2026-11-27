# frozen_string_literal: true

require 'digest'

# @summary The SHA-256 digest of a value, in hexadecimal: tells a value apart without holding it.
Puppet::Functions.create_function(:'nexus::digest') do
  # @param value The value, as a String or a Sensitive.
  # @return [String] Its SHA-256 digest.
  dispatch :digest do
    param 'Variant[String, Sensitive[String]]', :value
    return_type 'String'
  end

  def digest(value)
    Digest::SHA256.hexdigest(value.respond_to?(:unwrap) ? value.unwrap : value)
  end
end
