# frozen_string_literal: true
# rbs_inline: enabled

require_relative "leaks"
require_relative "patched_signatures"

module Sigfactory
  # A location explains a leak to the reader. It cannot identify a leak
  # across edits, since inserting a line moves every location below it.
  module PatchLeaks
    Entry = Data.define(
      :leak, #: Leaks::Leak
      :source, #: String
      :locals, #: Hash[String, Integer]
      :ending, #: String?
      :temporary #: String
    )

    #: (Array[Leaks::Leak]) { (String) -> String? } -> Array[Entry]
    def self.entries(leaks, &read)
      files = {} #: Hash[String, Array[String]]
      reads = {} #: Hash[String, Hash[Integer, Hash[String, Integer]]]
      endings = {} #: Hash[String, Hash[Integer, String]]
      temporary = {} #: Hash[String, String]
      leaks.map do |leak|
        path, _, number = leak.at.to_s.rpartition(":")
        lines = files[path] ||= (path.empty? ? "" : read.call(path).to_s).lines
        by_line = reads[path] ||= local_reads(lines.join)
        name = temporary[path] ||= unused(lines.join)
        empty = {} #: Hash[String, Integer]
        if leak.kind == "result" && lines[number.to_i - 1].to_s.include?("JSON.parse")
          ending = (endings[path] ||= final_expressions(lines))[number.to_i]
        end
        Entry.new(leak:, ending:, source: lines[number.to_i - 1].to_s.strip, locals: by_line.fetch(number.to_i, empty), temporary: name)
      end
    end

    # Guard what the method returns, not an intermediate parser result.
    # A call may continue on a later line, or be the right side of a
    # larger expression. Only replace a whole statement on its own lines.
    #: (Array[String]) -> Hash[Integer, String]
    def self.final_expressions(lines)
      found = {} #: Hash[Integer, String]
      Trees.nodes(Trees.of(lines.join).value).each do |node|
        next unless node.is_a?(Prism::DefNode) && node.body.is_a?(Prism::StatementsNode)

        last = node.body.body.last
        assignment = node.body.body[-2]
        if last.is_a?(Prism::LocalVariableReadNode) && assignment.is_a?(Prism::LocalVariableWriteNode) &&
            assignment.name == last.name && !assignment.slice.include?("<<") &&
            assignment.slice == lines[assignment.location.start_line - 1].to_s.strip && lines[last.location.start_line - 1].to_s.strip == last.slice
          found[assignment.location.start_line] ||= last.slice
        end
        next unless last
        number = last.location.start_line
        next unless lines[number - 1].to_s.include?("JSON.parse")
        statement = lines[(number - 1)...last.location.end_line].to_a.join.strip
        next unless statement.start_with?(last.slice)

        suffix = statement.delete_prefix(last.slice)
        next unless suffix.empty? || suffix.match?(/\A\s*#/)

        value = last.is_a?(Prism::ReturnNode) ? last.arguments&.arguments&.first : last
        next if last.is_a?(Prism::ReturnNode) && !last.arguments&.arguments&.one?
        next unless value.is_a?(Prism::CallNode) && value.slice.match?(/\A(?:::)?JSON\.parse\(/)
        # A heredoc's body can lie outside the node's source range,
        # including when interpolation changes the kind of string node.
        next if value.slice.include?("<<") || Trees.nodes(value).any? { _1.is_a?(Prism::BlockNode) }

        found[number] ||= value.slice + suffix
      end
      found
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

    # A rule can report a result without a source location. In that case
    # the reason alone (for example, "the rules give nil") is too broad
    # to identify a rename. Require an unambiguous pair of definitions
    # with the same owner, receiver, parameters and body.
    #: (Hash[String, String], Hash[String, String], ?surviving: Set[String]) -> Hash[String, String]
    def self.renames(before, after, surviving: Set.new)
      earlier = Set.new #: Set[String]
      later = Set.new #: Set[String]
      old = PatchedSignatures.defs(before, possible: earlier)
      now = PatchedSignatures.defs(after, possible: later)
      # A surviving method can change its locals, but its leak cannot
      # move to another method just because the two return the same call.
      surviving.merge(earlier & later)
      gone = old.except(*now.keys).values.group_by { identity(_1) }
      added = now.except(*old.keys).values.group_by { identity(_1) }
      names = {} #: Hash[String, String]
      gone.each do |key, removed|
        found = added[key]
        next unless removed.one? && found&.one?

        names[method_name(removed.fetch(0))] = method_name(found.fetch(0))
      end
      names
    end

    #: (PatchedSignatures::Def) -> [String, bool, String]
    def self.identity(definition)
      node = definition.node
      offset = node.name_loc.end_offset - node.location.start_offset
      code = PatchedSignatures.source(node).byteslice(offset..).to_s
      [definition.owner, definition.name.start_with?("self."), code]
    end

    #: (PatchedSignatures::Def) -> String
    def self.method_name(definition)
      owner = definition.owner.delete_prefix("::")
      name = definition.name
      name.start_with?("self.") ? "#{owner}.#{name.delete_prefix("self.")}" : "#{owner}##{name}"
    end

    # Match occurrences one for one. Prefer a surviving subject to a rename
    # so a second copy cannot consume the evidence for the original.
    #: (Array[Entry], Array[Entry], ?renames: Hash[String, String]) ?{ (Set[String]) -> Hash[String, String] } -> [Array[Entry], Integer]
    def self.compare(before, after, renames: {})
      # One queue per key keeps identical occurrences in their original
      # order. Only the unmatched entries need their Ruby source lexed.
      exact = before.group_by { key(_1) }
      fresh = after.reject { exact[key(_1)]&.shift }
      left = exact.values.flatten(1)
      unless fresh.empty? || left.empty?
        # Read the definitions only if there are unmatched leaks on both sides.
        surviving = Set.new #: Set[String]
        renames = yield(surviving) if block_given?
        remaining = left.filter_map { rename_key(_1, renames, surviving:) }.tally
        fresh = fresh.reject do |item|
          name = rename_key(item, surviving:)
          next false unless name && remaining.fetch(name, 0).positive?

          remaining[name] -= 1
          true
        end
      end
      [fresh, before.size - (after.size - fresh.size)]
    end

    #: (Entry) -> [String, String, String, String]
    def self.key(entry)
      leak = entry.leak
      [leak.kind, leak.type, leak.subject, reason(entry)]
    end

    #: (Entry, ?Hash[String, String]?, surviving: Set[String]) -> [String, String, bool, String, String, String?]?
    def self.rename_key(entry, renames = nil, surviving:)
      leak = entry.leak
      if leak.at
        return if entry.source.empty?

        name = leak.subject.delete_prefix("the result of ")
        kept = name if leak.kind == "result" && surviving.include?(name)
        [leak.kind, leak.type, true, shape(entry), reason(entry).sub(entry.source, "<source>"), kept]
      else
        subject = leak.subject
        if renames
          prefix, separator, name = subject.rpartition(" of ")
          renamed = renames[name]
          return unless renamed && !separator.empty?

          subject = prefix + separator + renamed
        end
        [leak.kind, leak.type, false, subject, reason(entry), nil]
      end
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
      if leak.kind == "result" && (ending = entry.ending)
        if ending.match?(/\A[a-z_]\w*\z/)
          return "#{at}: #{leak.subject} promises #{type}. After this assignment, write `::Kernel.raise(::TypeError) unless #{klass} === #{ending}`."
        end
        return "#{at}: #{leak.subject} promises #{type}. Replace the final expression with\n#{temp} = #{ending}\n::Kernel.raise(::TypeError) unless #{klass} === #{temp}\n#{temp}"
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
