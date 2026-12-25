# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../filtered_lists"
require_relative "matched_sizes"

module Sigfactory
  # What a match gave, where the code runs only behind the match:
  #
  #     return unless line =~ /\A(\w+): /
  #     name, rest = $1, $'
  #     File.exist?(name)
  #
  # The checker knows `$1` and `$'` as a String or nil wherever they stand.
  # Behind a match that held, the text in front of it, the matched one, and
  # the one behind it are strings, and so is a group that every match goes
  # through. A group that a match may leave out, as `(b)?` or one side of a
  # `|`, keeps the finding.
  #
  #     title.gsub(/\b(\w)/) { $1.upcase }
  #
  # A block of `gsub`, `sub`, or `scan` runs for each match alone, and so does
  # the branch of a `when`. `Regexp.last_match(1)` reads what `$1` does, and
  # `$~` and `Regexp.last_match` give the match itself.
  #
  # A later match in the same method gives the variables new values, and many
  # methods match, so no call may run between the match and the read of the
  # variable, but for those that match nothing: a few of Ruby's own (STILL),
  # and a method of the project's, whose variables of a match are its own.
  #
  # A match in a local has its groups as long as the local has the match, so
  # `found[1]` and `found[:name]` behind `found = line.match(/\A(?<name>\w+)/)`
  # are read by the pattern alone. `year, month = found.captures` is written as
  # the list of its groups, where every match gives each.
  #
  # `edits` writes `($1||::Kernel.raise)` in place of such a read, and the
  # checker says what is left of its refusals (LiteralShapes).
  #
  # It is pure: a tree in, the places of its text and what to write there out.
  # It knows Prism and nothing of Steep or files.
  class MatchValues
    # The variables of a match that hold no group.
    WHOLE = %i[$` $& $'].freeze #: Array[Symbol]

    # The methods that run a block for each match of their pattern, and those
    # whose value says whether it matched.
    EACH = %i[gsub gsub! sub sub! scan].freeze #: Array[Symbol]
    ASK = %i[=~ match ===].freeze #: Array[Symbol]

    # Methods of Ruby's own that match nothing. One of the app's under such a
    # name is written in Ruby, and a method written in Ruby has variables of a
    # match of its own.
    STILL = %i[
      upcase downcase capitalize swapcase to_s to_str to_i to_f to_r to_c to_sym strip lstrip rstrip chomp chop reverse length size empty? hex oct ord ljust rjust center
      + - * / % == != < > <= >= ! succ next << push include? key? fetch join dup freeze nil? first last new puts print p warn format sprintf raise Integer Float
    ].freeze #: Array[Symbol]

    # What a list or a hash is asked with where `[]` matches nothing.
    KEYS = [Prism::SymbolNode, Prism::IntegerNode, Prism::StringNode, Prism::RangeNode].freeze #: Array[Class]

    # What may be asked of the match itself, which matches nothing either.
    ASKED = %i[[] pre_match post_match begin end offset captures named_captures names to_a values_at].freeze #: Array[Symbol]

    # The lists of what the groups hold, with the first one each holds.
    LISTS = { captures: 1, to_a: 0 }.freeze #: Hash[Symbol, Integer]

    CALLED = /\$(?:[1-9~&'`])|\blast_match\b|\.match\b/ #: Regexp

    LEAVES = [Prism::ReturnNode, Prism::NextNode, Prism::BreakNode].freeze #: Array[Class]

    # What may not stand in a pattern whose groups are counted here: names and
    # conditions change how groups count, and a comment may hold a bracket.
    UNREAD = /\(\?(?:<[a-z_]|'|\(|#)|\\[gkKQE]|\(\?[a-z]*x/i #: Regexp

    # @rbs @defines: ^(String) -> bool
    # @rbs @closures: bool

    # What stands in a source for the value of an `#{}`.
    FILLED = "\0" #: String

    # Whether a match of the pattern gives the group a value each time. The
    # source is read without the x flag. What fills an `#{}` in front of the
    # group may hold a group itself, and one behind the group's start does not
    # move its number.
    # @rbs source: String
    # @rbs number: Integer
    #: (String, Integer) -> bool
    def self.always?(source, number)
      return false if UNREAD.match?(source)

      filled = source.index(FILLED) || source.size
      # Each open bracket: the number of its group, or nil, whether it asks for
      # what is not there, and whether a `|` stands in it. The first is the
      # pattern itself.
      open = [[0, false, false]] #: Array[[Integer?, bool, bool]]
      inside = nil #: Array[[Integer?, bool, bool]]?
      count = 0
      at = 0
      while at < source.size
        case source[at]
        when "\\" then at += 1
        when "["
          close = class_end(source, at) or return false
          at = close
        when "("
          plain = source[at + 1] != "?"
          count += 1 if plain
          open.push([(count if plain), source[at + 1, 2] == "?!" || source[at + 1, 3] == "?<!", false])
          if plain && count == number
            return false if at > filled

            inside = open.map(&:dup)
          end
        when "|"
          number_of, negative, = open.fetch(-1)
          open[-1] = [number_of, negative, true]
        when ")"
          closed = open.pop or return false
          return false if open.empty?

          # The bracket is one the group is in, or the group.
          if inside && inside.size > open.size
            return false if closed[1] || source[at + 1, 1].to_s.match?(/[?*{]/) || (closed[2] && closed[0] != number)

            inside.pop
          end
        end
        at += 1
      end
      !inside.nil? && open.one? && !open.fetch(0)[2]
    end

    # The pattern with a plain group for each named one, and their names. The
    # other groups of such a pattern have no number.
    # @rbs source: String
    #: (String) -> [String, Array[String]]
    def self.unnamed(source)
      names = [] #: Array[String]
      return [source, names] unless source.match?(/\(\?<[a-z_]/i)

      written = source.gsub(/\\.|\[(?:\\.|[^\]\\])*\]|\(\?<([a-z_]\w*)>|\((?!\?)/im) do |part|
        name = part[/\A\(\?<(\w+)>\z/, 1]
        names << name if name
        name ? "(" : part.sub(/\A\(\z/, "(?:")
      end
      [written, names]
    end

    # How many groups a pattern has, or nil where the text does not settle
    # it. The source is read without the x flag.
    # @rbs source: String
    #: (String) -> Integer?
    def self.groups(source)
      return if UNREAD.match?(source)

      count = 0
      at = 0
      while at < source.size
        case source[at]
        when "\\" then at += 1
        when "[" then at = class_end(source, at) || (return)
        when "(" then count += 1 if source[at + 1] != "?"
        end
        at += 1
      end
      count
    end

    # Where the `[` at the place ends.
    # @rbs source: String
    # @rbs at: Integer
    #: (String, Integer) -> Integer?
    def self.class_end(source, at)
      depth = 0
      while at < source.size
        case source[at]
        when "\\" then at += 1
        when "[" then depth += 1
        when "]"
          depth -= 1
          return at if depth.zero?
        end
        at += 1
      end
      nil
    end

    # matches says whether the app may define a method that matches (`=~` or
    # `match`) itself.
    # defines says whether a file of the app defines a method of the name.
    # @rbs defines: ^(String) -> bool
    #: (^(String) -> bool) -> void
    def initialize(defines)
      @defines = defines
      @closures = false
    end

    # Each place is as FilteredLists gives it.
    # @rbs program: Prism::Node
    #: (Prism::Node) -> Array[FilteredLists::place]
    def edits(program)
      found = [] #: Array[FilteredLists::place]
      groups = [] #: Array[Array[Prism::Node]]
      reads(program, []).each do |way|
        read = way.last or next
        @closures = closures?(way)
        next unless behind?(way, read, program)

        found.push(*there(read))
        groups << way if (number = group_of(read)) && number.positive?
      end
      # The slice goes around the read in it.
      found.push(*MatchedSizes.edits(groups) { |read, around| sources(read, around, program) })
      found + (@defines.call("match") ? [] : held(program, program))
    end

    private

    # The source of each pattern in the def that has the group of the read,
    # with the group's number, and whether case counts in it. One of the x
    # flag counts for none.
    # @rbs read: Prism::Node
    # @rbs around: Prism::Node
    # @rbs program: Prism::Node
    #: (Prism::Node, Prism::Node, Prism::Node) -> Array[[String, Integer, bool]]
    def sources(read, around, program)
      number = group_of(read) or return []
      found = [] #: Array[Prism::RegularExpressionNode | Prism::InterpolatedRegularExpressionNode]
      each(around) { |node| (pattern = pattern_of(node, program)) && found << pattern }
      found.map { |pattern| [pattern.extended? ? "" : source_of(pattern), number, !pattern.ignore_case?] }
    end

    # @rbs read: Prism::Node
    #: (Prism::Node) -> Array[FilteredLists::place]
    def there(read) = [FilteredLists.front(read.location, "("), FilteredLists.behind(read.location, "||::Kernel.raise)")]

    # The groups read from a match that a def, or the file, keeps in a local.
    # @rbs around: Prism::Node
    # @rbs program: Prism::Node
    #: (Prism::Node, Prism::Node) -> Array[FilteredLists::place]
    def held(around, program)
      matches = {} #: Hash[Symbol, Array[Prism::Node?]]
      reads = [] #: Array[Prism::CallNode]
      lists = {} #: Hash[Prism::CallNode, Prism::CallNode]
      lists.compare_by_identity
      inner = [] #: Array[Prism::Node]
      waiting = around.compact_child_nodes
      while (node = waiting.shift)
        if node.is_a?(Prism::DefNode)
          inner << node
          next
        end
        waiting.concat(node.compact_child_nodes)
        case node
        when Prism::LocalVariableWriteNode then (matches[node.name] ||= []) << asked(node.value, program)
        when Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode,
             Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::BlockParameterNode, Prism::RequiredKeywordParameterNode,
             Prism::OptionalKeywordParameterNode, Prism::KeywordRestParameterNode, Prism::BlockLocalVariableNode
          (matches[node.name] ||= []) << nil if node.name
        when Prism::CallNode then 
          if list?(node)
            lists[node] ||= node
          elsif (list = node.receiver).is_a?(Prism::CallNode) && list?(list) && node.name == :map && node.arguments.nil? && node.block.is_a?(Prism::BlockArgumentNode) && node.block.expression.is_a?(Prism::SymbolNode) && !node.safe_navigation?
            lists[list] = node
          end
          reads << node if node.name == :[] && node.receiver.is_a?(Prism::LocalVariableReadNode) && !node.safe_navigation?
        end
      end
      found = reads.select do |read|
        local = read.receiver
        given = matches.fetch(local.name, []) if local.is_a?(Prism::LocalVariableReadNode)
        given && given.any? && given.all? { |pattern| pattern && group?(pattern, read) }
      end
      found.flat_map { there(_1) } + lists.flat_map { |list, whole| listed(list, whole, matches) } + inner.flat_map { held(_1, program) }
    end

    # The pattern of a `match` call.
    # @rbs value: Prism::Node
    # @rbs program: Prism::Node
    #: (Prism::Node, Prism::Node) -> (Prism::RegularExpressionNode | Prism::InterpolatedRegularExpressionNode | nil)
    def asked(value, program)
      return unless value.is_a?(Prism::CallNode) && value.name == :match && value.block.nil?

      pattern_of(value.receiver, program) || pattern_of(value.arguments&.arguments&.first, program)
    end

    # Whether the call lists what the groups of a match in a local hold.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def list?(node) = LISTS.key?(node.name) && node.receiver.is_a?(Prism::LocalVariableReadNode) && node.arguments.nil? && node.block.nil? && !node.safe_navigation?

    # `[(found[1]||::Kernel.raise)]` for `found.captures`, with the method that
    # a `map(&:to_i)` behind it calls on each, where each match that the local
    # may hold gives as many groups.
    # @rbs list: Prism::CallNode
    # @rbs whole: Prism::CallNode
    # @rbs matches: Hash[Symbol, Array[Prism::Node?]]
    #: (Prism::CallNode, Prism::CallNode, Hash[Symbol, Array[Prism::Node?]]) -> Array[FilteredLists::place]
    def listed(list, whole, matches)
      local = list.receiver
      return [] unless local.is_a?(Prism::LocalVariableReadNode) && whole.location.start_line == whole.location.end_line

      count, *others = matches.fetch(local.name, []).map { every(_1) }.uniq
      return [] if count.nil? || others.any?

      block = whole.block
      each = block.expression if block.is_a?(Prism::BlockArgumentNode)
      behind = ".#{each.unescaped}" if each.is_a?(Prism::SymbolNode)
      [FilteredLists.over(whole.location, "[#{(LISTS.fetch(list.name)..count).map { "(#{local.name}[#{_1}]||::Kernel.raise)#{behind}" }.join(",")}]")]
    end

    # How many groups the pattern has, where each match gives all of them.
    # @rbs pattern: Prism::Node?
    #: (Prism::Node?) -> Integer?
    def every(pattern)
      return unless pattern.is_a?(Prism::RegularExpressionNode) && !pattern.extended?

      source, = self.class.unnamed(source_of(pattern))
      count = self.class.groups(source) or return
      count if count.positive? && (1..count).all? { self.class.always?(source, _1) }
    end

    # Whether each match of the pattern gives the group that the call reads.
    # @rbs pattern: Prism::RegularExpressionNode | Prism::InterpolatedRegularExpressionNode
    # @rbs read: Prism::CallNode
    #: (Prism::RegularExpressionNode | Prism::InterpolatedRegularExpressionNode, Prism::CallNode) -> bool
    def group?(pattern, read)
      given = read.arguments&.arguments || [] #: Array[Prism::Node]
      return false if pattern.extended? || !given.one?

      source, names = self.class.unnamed(source_of(pattern))
      number = case (key = given.first)
               when Prism::IntegerNode then key.value
               when Prism::SymbolNode, Prism::StringNode then names.index(key.unescaped)&.succ
               end
      return false if number.nil? || number.negative? || names.uniq.size < names.size

      number.zero? || self.class.always?(source, number)
    end

    # The reads of what a match gave, each with the nodes around it.
    # @rbs node: Prism::Node
    # @rbs above: Array[Prism::Node]
    #: (Prism::Node, Array[Prism::Node]) -> Array[Array[Prism::Node]]
    def reads(node, above)
      way = [*above, node]
      return [way] if variable?(node)

      node.compact_child_nodes.flat_map { reads(_1, way) }
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def variable?(node) = !group_of(node).nil? || (node.is_a?(Prism::BackReferenceReadNode) && WHOLE.include?(node.name)) || match?(node)

    # Whether the node reads the match itself: `$~` or `Regexp.last_match`.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def match?(node)
      return node.name == :$~ if node.is_a?(Prism::GlobalVariableReadNode)

      node.is_a?(Prism::CallNode) && node.name == :last_match && node.arguments.nil? && node.block.nil? && %w[Regexp ::Regexp].include?(node.receiver&.slice)
    end

    # The group that the node reads: `$1` or `Regexp.last_match(1)`.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Integer?
    def group_of(node)
      return node.number if node.is_a?(Prism::NumberedReferenceReadNode)
      return unless node.is_a?(Prism::CallNode) && node.name == :last_match && %w[Regexp ::Regexp].include?(node.receiver&.slice)

      given = node.arguments&.arguments || []
      number = given.first
      number.value if given.one? && number.is_a?(Prism::IntegerNode) && !number.value.negative?
    end

    # Whether a match that gives the variable stands right in front of its
    # read: the condition around it, or a statement above it that leaves
    # where nothing matched.
    # @rbs way: Array[Prism::Node]
    # @rbs read: Prism::Node
    # @rbs program: Prism::Node
    #: (Array[Prism::Node], Prism::Node, Prism::Node) -> bool
    def behind?(way, read, program)
      child = read
      (way[0...-1] || []).reverse_each do |around|
        inside = child
        child = around
        case around
        when Prism::StatementsNode
          test = around.body.take_while { !_1.equal?(inside) }.reverse.find { calls?(_1) }
          return matched?(test, read, program) if test
        when Prism::IfNode, Prism::UnlessNode
          next if inside.equal?(around.predicate)
          return true if inside.equal?(around.statements) && (around.is_a?(Prism::IfNode) ? matches?(around.predicate, read, program) : misses?(around.predicate, read, program))
          return false if calls?(around.predicate)
        when Prism::AndNode, Prism::OrNode
          next if inside.equal?(around.left)
          return true if around.is_a?(Prism::AndNode) ? matches?(around.left, read, program) : misses?(around.left, read, program)
          return false if calls?(around.left)
        when Prism::WhenNode
          return inside.equal?(around.statements) && !@defines.call("===") && around.conditions.all? { pattern?(_1, read, program) }
        when Prism::BlockNode
          return false unless inside.equal?(around.body)
        when Prism::BeginNode
          return false if around.rescue_clause || around.ensure_clause
        else
          return false unless THROUGH.include?(around.class)
          # A block runs when the call says so.
          return each_match?(around, read, program) if around.is_a?(Prism::CallNode) && inside.equal?(around.block)
          return false if around.compact_child_nodes.take_while { !_1.equal?(inside) }.any? { calls?(_1) }
        end
      end
      false
    end

    # Whether the call runs its block for each match of such a pattern.
    # @rbs call: Prism::CallNode
    # @rbs read: Prism::Node
    # @rbs program: Prism::Node
    #: (Prism::CallNode, Prism::Node, Prism::Node) -> bool
    def each_match?(call, read, program)
      given = call.arguments&.arguments || []
      EACH.include?(call.name) && !call.receiver.nil? && given.one? && !@defines.call(call.name.to_s) && pattern?(given.first, read, program)
    end

    # Whether a statement leaves where nothing matched.
    # @rbs statement: Prism::Node
    # @rbs read: Prism::Node
    # @rbs program: Prism::Node
    #: (Prism::Node, Prism::Node, Prism::Node) -> bool
    def matched?(statement, read, program)
      case statement
      when Prism::UnlessNode then statement.else_clause.nil? && leaves?(statement.statements&.body&.last) && matches?(statement.predicate, read, program)
      when Prism::IfNode then statement.subsequent.nil? && leaves?(statement.statements&.body&.last) && misses?(statement.predicate, read, program)
      when Prism::OrNode then leaves?(statement.right) && matches?(statement.left, read, program)
      else false
      end
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def leaves?(node) = LEAVES.include?(node.class) || (node.is_a?(Prism::CallNode) && node.name == :raise && node.receiver.nil?)

    # Whether the last match of a condition that holds is such a one.
    # @rbs test: Prism::Node
    # @rbs read: Prism::Node
    # @rbs program: Prism::Node
    #: (Prism::Node, Prism::Node, Prism::Node) -> bool
    def matches?(test, read, program)
      test = inner(test)
      return matches?(test.right, read, program) || (!calls?(test.right) && matches?(test.left, read, program)) if test.is_a?(Prism::AndNode)
      return false unless test.is_a?(Prism::CallNode) && test.block.nil? && !@defines.call(test.name.to_s)
      return misses?(test.receiver, read, program) if test.name == :! && test.receiver
      return false unless ASK.include?(test.name)

      # `"(a)" === line` compares two texts.
      sides = test.name == :=== ? [test.receiver] : [test.receiver, test.arguments&.arguments&.first]
      sides.any? { pattern?(_1, read, program) }
    end

    # Whether a condition that does not hold has such a match for its last
    # one: `line !~ /a/`, `!(line =~ /a/)`, or `line.empty? || line !~ /a/`.
    # @rbs test: Prism::Node
    # @rbs read: Prism::Node
    # @rbs program: Prism::Node
    #: (Prism::Node, Prism::Node, Prism::Node) -> bool
    def misses?(test, read, program)
      test = inner(test)
      return misses?(test.right, read, program) || (!calls?(test.right) && misses?(test.left, read, program)) if test.is_a?(Prism::OrNode)
      return false unless test.is_a?(Prism::CallNode) && test.block.nil? && !@defines.call(test.name.to_s)
      if test.name == :! && (asked = test.receiver)
        # `(line =~ /a/)&.!` does not hold where nothing matched either.
        return !test.safe_navigation? && matches?(asked, read, program)
      end

      # Ruby asks `=~` for the answer.
      test.name == :!~ && !@defines.call("=~") && [test.receiver, test.arguments&.arguments&.first].any? { pattern?(_1, read, program) }
    end

    # Whether the method around a read holds a block or a lambda beside it
    # that may match. Such a one shares the variables of the match, and may be
    # what a method of the project's or a `[]` runs.
    # @rbs way: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def closures?(way)
      around = way.reverse.find { _1.is_a?(Prism::DefNode) } || way.fetch(0)
      each(around) do |one|
        next unless (one.is_a?(Prism::BlockNode) || one.is_a?(Prism::LambdaNode)) && way.none? { _1.equal?(one) }

        each(one) { return true if MATCHERS.include?(_1.class) || (_1.is_a?(Prism::CallNode) && MATCHING.include?(_1.name)) }
      end
      false
    end

    # What stands in brackets.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Prism::Node
    def inner(node)
      body = node.body if node.is_a?(Prism::ParenthesesNode)
      only = body.body.first if body.is_a?(Prism::StatementsNode) && body.body.one?
      only ? inner(only) : node
    end

    # Whether the node is a pattern whose every match gives what is read.
    # @rbs node: Prism::Node?
    # @rbs read: Prism::Node
    # @rbs program: Prism::Node
    #: (Prism::Node?, Prism::Node, Prism::Node) -> bool
    def pattern?(node, read, program)
      pattern = pattern_of(node, program) or return false
      number = group_of(read)
      return true if number.nil? || number.zero?

      !pattern.extended? && self.class.always?(source_of(pattern), number)
    end

    # The pattern a node is: written out, or a constant that the file writes
    # once, with one.
    # @rbs node: Prism::Node?
    # @rbs program: Prism::Node
    #: (Prism::Node?, Prism::Node) -> (Prism::RegularExpressionNode | Prism::InterpolatedRegularExpressionNode)?
    def pattern_of(node, program)
      return node if node.is_a?(Prism::RegularExpressionNode) || node.is_a?(Prism::InterpolatedRegularExpressionNode)
      return unless node.is_a?(Prism::ConstantReadNode)

      writes = [] #: Array[Prism::ConstantWriteNode]
      each(program) { writes << _1 if _1.is_a?(Prism::ConstantWriteNode) && _1.name == node.name }
      value = writes.first&.value
      value if writes.one? && (value.is_a?(Prism::RegularExpressionNode) || value.is_a?(Prism::InterpolatedRegularExpressionNode))
    end

    # @rbs pattern: Prism::RegularExpressionNode | Prism::InterpolatedRegularExpressionNode
    #: (Prism::RegularExpressionNode | Prism::InterpolatedRegularExpressionNode) -> String
    def source_of(pattern)
      return pattern.content if pattern.is_a?(Prism::RegularExpressionNode)

      pattern.parts.map { |part| part.is_a?(Prism::StringNode) ? part.content : FILLED }.join
    end

    # Whether the node runs a method, or a `case`, which may match.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def calls?(node)
      each(node) { return true unless QUIET.include?(_1.class) || (_1.is_a?(Prism::CallNode) && _1.block.nil? && still?(_1)) || variable?(_1) }
      false
    end

    # Whether the call itself leaves the variables of the last match alone.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def still?(call)
      return true if STILL.include?(call.name) || (ASKED.include?(call.name) && match?(call.receiver))
      return false if @closures
      return KEYS.include?(call.arguments&.arguments&.first.class) if %i[[] []=].include?(call.name)

      # A method of the project's, unless Ruby has one of the name that
      # matches.
      call.receiver.nil? && !MATCHING.include?(call.name) && @defines.call(call.name.to_s)
    end

    # Ruby's own methods that match on an object of any class.
    MATCHING = %i[=~ !~ === match gsub gsub! sub sub! scan slice slice! index rindex byteindex byterindex partition rpartition split start_with? grep grep_v any? all? none? one?
      send __send__ public_send instance_eval instance_exec class_eval class_exec module_eval module_exec eval].freeze #: Array[Symbol]

    MATCHERS = [Prism::CaseNode, Prism::CaseMatchNode, Prism::MatchWriteNode, Prism::MatchLastLineNode, Prism::InterpolatedMatchLastLineNode].freeze #: Array[Class]

    # The code that runs no method, but for what stands in it.
    QUIET = [
      Prism::LocalVariableWriteNode, Prism::LocalVariableReadNode, Prism::LocalVariableTargetNode, Prism::MultiWriteNode, Prism::ArrayNode, Prism::NumberedReferenceReadNode,
      Prism::BackReferenceReadNode, Prism::StringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::SelfNode, Prism::InstanceVariableReadNode,
      Prism::InstanceVariableWriteNode, Prism::ArgumentsNode, Prism::StatementsNode, Prism::ParenthesesNode, Prism::EmbeddedStatementsNode, Prism::InterpolatedStringNode, Prism::ConstantReadNode,
      Prism::ConstantPathNode, Prism::RangeNode, Prism::HashNode, Prism::KeywordHashNode, Prism::AssocNode, Prism::IfNode, Prism::UnlessNode, Prism::ElseNode, Prism::AndNode, Prism::OrNode
    ].freeze #: Array[Class]

    # The code that runs what stands in it once, from left to right.
    THROUGH = [
      Prism::CallNode, Prism::ArgumentsNode, Prism::MultiWriteNode, Prism::ArrayNode, Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode, Prism::ParenthesesNode,
      Prism::EmbeddedStatementsNode, Prism::InterpolatedStringNode, Prism::HashNode, Prism::KeywordHashNode, Prism::AssocNode, Prism::ElseNode, Prism::ReturnNode, Prism::YieldNode
    ].freeze #: Array[Class]

    # @rbs node: Prism::Node
    # @rbs &block: (Prism::Node) -> void
    #: (Prism::Node) { (Prism::Node) -> void } -> void
    def each(node, &block)
      yield node
      node.compact_child_nodes.each { each(_1, &block) }
    end
  end
end
