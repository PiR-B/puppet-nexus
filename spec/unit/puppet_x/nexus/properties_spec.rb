# frozen_string_literal: true

require 'spec_helper'
require_relative '../../../../lib/puppet_x/nexus/properties'

describe PuppetX::Nexus::Properties do
  # The file as Nexus 3.98 writes it back at start
  let(:written_by_nexus) do
    <<~PROPERTIES
      #2026-12-03 21:19:54,304+0000
      #Thu Dec 03 21:19:54 UTC 2026
      jdbcUrl=jdbc\\:postgresql\\://db.example.com\\:5432/nexus
      name=nexus
      password=pa\\=ss\\:w\\#rd\\\\
      type=jdbc
      username=nexus
    PROPERTIES
  end

  it 'reads the values unescaped, the comments left out' do
    expect(described_class.parse(written_by_nexus)).to eq(
      'jdbcUrl' => 'jdbc:postgresql://db.example.com:5432/nexus', 'name' => 'nexus', 'password' => 'pa=ss:w#rd\\', 'type' => 'jdbc', 'username' => 'nexus',
    )
  end

  it 'writes what it reads back to the same values' do
    properties = described_class.parse(written_by_nexus)
    expect(described_class.parse(described_class.dump(properties, 'a comment'))).to eq(properties)
  end

  it 'escapes as Java does' do
    expect(described_class.dump({ 'url' => 'jdbc:postgresql://h:5432/n', 'p' => " a=b!é\t" })).to eq("p=\\ a\\=b\\!\\u00E9\\t\nurl=jdbc\\:postgresql\\://h\\:5432/n\n")
  end

  it 'reads the other separators, white space, continuation lines and unicode escapes' do
    text = "a : 1\nb 2\n  ! comment\nc=one \\\n    two\nd=\\u00e9\\uD83D\\uDE00\ne\n"
    expect(described_class.parse(text)).to eq('a' => '1', 'b' => '2', 'c' => 'one two', 'd' => "é\u{1F600}", 'e' => '')
    expect(described_class.parse(described_class.dump(described_class.parse(text)))).to eq(described_class.parse(text))
  end

  it 'takes a value given plain or escaped as in the file' do
    expect(described_class.plain('jdbc\\:postgresql\\://db\\:5432/nexus')).to eq('jdbc:postgresql://db:5432/nexus')
    expect(described_class.plain('jdbc:postgresql://db:5432/nexus')).to eq('jdbc:postgresql://db:5432/nexus')
  end
end
