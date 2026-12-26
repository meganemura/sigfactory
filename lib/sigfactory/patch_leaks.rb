# frozen_string_literal: true
# rbs_inline: enabled

require_relative "leaks"

module Sigfactory
  # A location explains a leak to the reader. It cannot identify a leak
  # across edits, since inserting a line moves every location below it.
  module PatchLeaks
    Entry = Data.define(
      :leak, #: Leaks::Leak
      :source #: String
    )

    #: (Array[Leaks::Leak]) { (String) -> String? } -> Array[Entry]
    def self.entries(leaks, &read)
      files = {} #: Hash[String, Array[String]]
      leaks.map do |leak|
        path, _, number = leak.at.to_s.rpartition(":")
        lines = files[path] ||= (path.empty? ? "" : read.call(path).to_s).lines
        Entry.new(leak:, source: lines[number.to_i - 1].to_s.strip)
      end
    end

    # Match occurrences one for one. Prefer a surviving subject to a rename
    # so a second copy cannot consume the evidence for the original.
    #: (Array[Entry], Array[Entry]) -> [Array[Entry], Integer]
    def self.compare(before, after)
      left = before.dup
      fresh = after.dup
      [false, true].each do |rename|
        fresh.delete_if do |item|
          index = left.index do |old|
            next false unless old.leak.kind == item.leak.kind && old.leak.type == item.leak.type

            if rename
              !item.source.empty? && shape(old.source) == shape(item.source) &&
                reason(old).sub(old.source, "<source>") == reason(item).sub(item.source, "<source>")
            else
              old.leak.subject == item.leak.subject && reason(old) == reason(item)
            end
          end
          index ? !!left.delete_at(index) : false
        end
      end
      [fresh, left.size]
    end

    #: (Entry) -> String
    def self.reason(entry) = entry.leak.what.gsub(Leaks::PLACE, "<location>")

    #: (String) -> String
    def self.shape(source)
      # Keep constants, method names and literals. Renaming the local
      # passed to JSON.parse does not turn it into a different parser.
      tokens = Prism.lex(source).value.map { _1[0] }
      tokens.each_with_index.map do |token, index|
        local = token.type == :IDENTIFIER && !%i[DOT AMPERSAND_DOT COLON_COLON].include?(tokens[index - 1]&.type) &&
          tokens[index + 1]&.value != "("
        local ? "_" : token.value
      end.join(" ")
    end

    # A guard belongs immediately before the value it checks. Avoid
    # guessing a class for structural types or evaluating a call twice.
    #: (Entry) -> String?
    def self.advice(entry)
      leak = entry.leak
      type = leak.type
      return unless type.match?(/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/)
      return unless (at = leak.at)
      return unless %w[result argument store].include?(leak.kind)

      source = entry.source
      if leak.kind == "result" && source.match?(/\AJSON\.parse\([a-z_]\w*\)\z/)
        return "#{at}: #{leak.subject} promises #{type}. Replace the final expression with\nvalue = #{source}\nraise(TypeError) unless #{type} === value\nvalue"
      end
      local = source[/\A([a-z_]\w*)\z/, 1] || source[/\A(?:@[a-z_]\w*\s*=\s*)([a-z_]\w*)\z/, 1]
      name = leak.subject.split(/[.#]/).last
      if leak.kind == "argument" && name
        local = source[/\A(?:\w+\.)?#{Regexp.escape(name)}\(([a-z_]\w*)\)\z/, 1]
      end
      return unless local && !%w[nil true false self].include?(local)

      "#{at}: #{leak.subject} promises #{type}, but #{leak.what}. Before this line, write `raise(TypeError) unless #{type} === #{local}`."
    end
  end
end
