# frozen_string_literal: true
# rbs_inline: enabled

require_relative "leaks"

module Sigfactory
  # A location explains a leak to the reader. It cannot identify a leak
  # across edits, since inserting a line moves every location below it.
  module PatchLeaks
    Entry = Data.define(
      :leak, #: Leaks::Leak
      :source, #: String
      :locals, #: Hash[String, Integer]
      :temporary #: String
    )

    #: (Array[Leaks::Leak]) { (String) -> String? } -> Array[Entry]
    def self.entries(leaks, &read)
      files = {} #: Hash[String, Array[String]]
      reads = {} #: Hash[String, Hash[Integer, Hash[String, Integer]]]
      temporary = {} #: Hash[String, String]
      leaks.map do |leak|
        path, _, number = leak.at.to_s.rpartition(":")
        lines = files[path] ||= (path.empty? ? "" : read.call(path).to_s).lines
        by_line = reads[path] ||= local_reads(lines.join)
        name = temporary[path] ||= unused(lines.join)
        empty = {} #: Hash[String, Integer]
        Entry.new(leak:, source: lines[number.to_i - 1].to_s.strip, locals: by_line.fetch(number.to_i, empty), temporary: name)
      end
    end

    # Only the complete scope tells a local read from a bare method call.
    #: (String) -> Hash[Integer, Hash[String, Integer]]
    def self.local_reads(text)
      found = {} #: Hash[Integer, Hash[String, Integer]]
      collect_reads(Trees.of(text).value, [], found)
      found
    end

    #: (Prism::Node, Array[Symbol], Hash[Integer, Hash[String, Integer]]) -> void
    def self.collect_reads(node, scope, found)
      scope = node.locals if node.is_a?(Prism::DefNode)
      if node.is_a?(Prism::LocalVariableReadNode)
        # A rename keeps the slot. Switching between two arguments does not.
        (found[node.location.start_line] ||= {})[node.name.to_s] = scope.index(node.name) || -1
      end
      node.compact_child_nodes.each { collect_reads(_1, scope, found) }
    end

    #: (String) -> String
    def self.unused(text)
      name = "value"
      name = "checked_#{name}" while text.include?(name)
      name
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
              !item.source.empty? && shape(old) == shape(item) &&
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

    #: (Entry) -> String
    def self.shape(entry)
      # Keep constants, method names and literals. Renaming the local
      # passed to JSON.parse does not turn it into a different parser.
      tokens = Prism.lex(entry.source).value.map { _1[0] }
      tokens.each_with_index.map do |token, index|
        local = token.type == :IDENTIFIER && entry.locals.include?(token.value) && !%i[DOT AMPERSAND_DOT COLON_COLON].include?(tokens[index - 1]&.type) &&
          tokens[index + 1]&.value != "("
        local ? "_#{entry.locals.fetch(token.value)}" : token.value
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
      klass = "::#{type.delete_prefix("::")}"
      temp = entry.temporary
      if leak.kind == "result" && source.match?(/\AJSON\.parse\([a-z_]\w*\)\z/)
        return "#{at}: #{leak.subject} promises #{type}. Replace the final expression with\n#{temp} = #{source}\n::Kernel.raise(::TypeError) unless #{klass} === #{temp}\n#{temp}"
      end
      local = source[/\A([a-z_]\w*)\z/, 1] || source[/\A(?:@[a-z_]\w*\s*=\s*)([a-z_]\w*)\z/, 1]
      name = leak.subject.split(/[.#]/).last
      if leak.kind == "argument" && name
        local = source[/\A(?:\w+\.)?#{Regexp.escape(name)}\(([a-z_]\w*)\)\z/, 1]
      end
      return unless local && entry.locals.include?(local)

      "#{at}: #{leak.subject} promises #{type}, but #{leak.what}. Before this line, write `::Kernel.raise(::TypeError) unless #{klass} === #{local}`."
    end
  end
end
