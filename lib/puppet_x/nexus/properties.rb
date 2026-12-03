# frozen_string_literal: true

# The namespace of the helpers of Puppet modules
module PuppetX; end

# The helpers of this module
module PuppetX::Nexus; end

# Java properties files, as java.util.Properties reads and writes them: Nexus writes some of its files
# back in a form of its own (a time stamp, its key order, its escaping), so they are compared by value
module PuppetX::Nexus::Properties
  # The properties of a file's text, values unescaped
  def self.parse(text)
    logical_lines(text).each_with_object({}) do |line, properties|
      key, value = split(line)
      properties[unescape(key)] = unescape(value)
    end
  end

  # The text of the properties, sorted by key, escaped as Java writes them
  def self.dump(properties, comment = nil)
    lines = comment ? ["# #{comment}"] : []
    properties.keys.sort.each { |key| lines << "#{escape(key, true)}=#{escape(properties[key].to_s, false)}" }
    lines.join("\n") + "\n"
  end

  # A value given escaped as in the file (jdbc\:postgresql\://db\:5432/nexus) or plain: plain
  def self.plain(value)
    (value.is_a?(String) && value.match?(%r{\\[:=#! \\]})) ? unescape(value) : value
  end

  # The lines of the text that hold a property, continuation lines joined
  def self.logical_lines(text)
    lines = []
    current = nil
    text.to_s.each_line do |raw|
      line = raw.chomp
      line = line.lstrip
      if current.nil?
        next if line.empty? || line.start_with?('#', '!')

        current = +''
      end
      if continued?(line)
        current << line[0...-1]
      else
        lines << (current << line)
        current = nil
      end
    end
    lines << current unless current.nil?
    lines
  end

  # An odd number of backslashes at the end continues the line
  def self.continued?(line)
    line[%r{\\*\z}].length.odd?
  end

  # The key ends at the first unescaped =, : or white space; one separator and the white space around
  # it are skipped
  def self.split(line)
    index = 0
    while index < line.length
      char = line[index]
      if char == '\\'
        index += 2
        next
      end
      break if ['=', ':', ' ', "\t", "\f"].include?(char)

      index += 1
    end
    key = line[0...index]
    rest = line[index..].to_s.sub(%r{\A[ \t\f]*}, '')
    rest = rest[1..].sub(%r{\A[ \t\f]*}, '') if rest.start_with?('=', ':')
    [key, rest]
  end

  ESCAPES = { 't' => "\t", 'n' => "\n", 'r' => "\r", 'f' => "\f" }.freeze unless const_defined?(:ESCAPES, false)

  # \uXXXX in a row are UTF-16 code units (a pair for a character outside the basic plane)
  def self.unescape(text)
    text.gsub(%r{\\u([0-9A-Fa-f]{4}(?:\\u[0-9A-Fa-f]{4})*)|\\(.)}m) do
      units = Regexp.last_match(1)
      if units
        units.split('\\u').map(&:hex).pack('n*').force_encoding('UTF-16BE').encode('UTF-8')
      else
        ESCAPES.fetch(Regexp.last_match(2), Regexp.last_match(2))
      end
    end
  end

  def self.escape(text, key)
    escaped = text.each_char.with_index.map do |char, index|
      case char
      when '\\' then '\\\\'
      when "\t" then '\\t'
      when "\n" then '\\n'
      when "\r" then '\\r'
      when "\f" then '\\f'
      when '=', ':', '#', '!' then "\\#{char}"
      when ' ' then (key || index.zero?) ? '\\ ' : ' '
      else
        (char.ord < 0x20 || char.ord > 0x7e) ? char.encode('UTF-16BE').unpack('n*').map { |unit| '\\u%04X' % unit }.join : char
      end
    end
    escaped.join
  end
end
