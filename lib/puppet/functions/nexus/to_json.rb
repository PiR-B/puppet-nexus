# frozen_string_literal: true

require 'json'

# @summary Write data as indented JSON, without a dependency on a particular stdlib version.
Puppet::Functions.create_function(:'nexus::to_json') do
  # @param data The data to write.
  # @return [String] The JSON text, with a final newline.
  dispatch :to_json do
    param 'Data', :data
    return_type 'String'
  end

  def to_json(data)
    "#{JSON.pretty_generate(data)}\n"
  end
end
