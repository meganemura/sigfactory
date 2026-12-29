# frozen_string_literal: true

require "rbs"

# sigtap adc82bd counts early exits as calls, but only records a return
# denominator for optional or union results with --narrow. Use T | T in
# the disposable monitor only. Both arms must be the original spelling.
input, output = ARGV
source = File.read(input)
copy = source.gsub(/ -> (bool|nil|::String|::Symbol|::Integer)$/) { " -> (#{$1} | #{$1})" }
signature = lambda do |text, duplicate|
  RBS::Parser.parse_signature(text).last.flat_map do |decl|
    decl.members.map do |member|
      type = member.overloads.fetch(0).method_type.type.return_type
      if duplicate
        raise "Expected two equal arms" unless type.is_a?(RBS::Types::Union) && type.types.size == 2 &&
                                              type.types.first.to_s == type.types.last.to_s
        type = type.types.first
      end
      [decl.name.to_s, member.name, type.to_s]
    end
  end
end
raise "Monitor changed the table" unless signature.call(copy, true) == signature.call(source, false)

File.write(output, copy)
