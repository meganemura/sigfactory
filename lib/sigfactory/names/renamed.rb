# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "asked_methods"
require_relative "block_symbols"
require_relative "../closed_world"
require_relative "computed_names"
require_relative "folds"
require_relative "given_names"
require_relative "../literal"
require_relative "../outline"
require_relative "file_templates"
require_relative "list_prepends"
require_relative "request_keys"
require_relative "string_bodies"

module Sigfactory
  # The app's other names for the methods of Ruby that change a class or
  # call a method by its name, as `alias attach extend` gives `attach`.
  # Every reader that asks what the app's code may replace looks for Ruby's
  # own names, so the app's texts are given to them with those names put
  # back: one place here, in place of a list of aliases in each reader. It
  # is pure: texts in, texts out, each line where it was. It knows Prism and
  # nothing of Steep or files.
  #
  # A name counts wherever a text gives it, for calls in every text on any
  # receiver, since which class holds it says nothing sure about the
  # receiver of a call. Where a text gives one that it does not spell, or
  # keeps a mixer as an object that may be called anywhere, a method that
  # mixes any module into anything stands at the head of that text. The same
  # holds where a text hands a mixer's name to a call that runs it on values
  # it holds, as `[Coupon, Loud].reduce(:extend)` does: every symbol of a
  # mixer that a call takes counts, since the app's own methods may run it
  # too, and a fold by a name that the text does not give counts as one.
  #
  # One of Ruby's names that a literal gives in parts or by an escape, as
  # `:"ex\x74end"` does, is written out first, since each reader looks for
  # the word before it parses a text. And a `prepend` that adds to a list or
  # a string goes by another word (ListPrepends), a template of a file that
  # the texts hold is a string (FileTemplates), a method object that a text only
  # asks or calls at once is none (AskedMethods), and a string that a class body
  # ran as code is the block that does the same (StringBodies).
  class Renamed
    # The methods of Ruby that the readers look for by name. GivenNames gives
    # its own list, since a name missing here hides a caller from it.
    WATCHED = (ClosedWorld::MIXERS + ClosedWorld::SENDS + ClosedWorld::BODIES + ClosedWorld::STRING_EVALS + GivenNames::HANDS.map(&:to_sym) +
               %i[define_method define_singleton_method alias_method remove_method undef_method instance_variable_set const_set]).to_set.freeze #: Set[Symbol]

    # Those whose other names are put back. The readers of a class_eval find
    # its other names themselves, and trust a call under one less than the
    # same call by Ruby's name.
    PUT_BACK = (WATCHED - ClosedWorld::BODIES - ClosedWorld::STRING_EVALS).freeze #: Set[Symbol]

    # The calls that give a method another name, or make a method of a
    # method object.
    NAMERS = %i[alias_method define_method define_singleton_method def_delegator def_instance_delegator def_single_delegator instance_delegate delegate].to_set.freeze #: Set[Symbol]

    # Any text that may hold one, so an app with none is not parsed.
    HINT = /\balias|\bdef_\w*delegator|\bdelegate|\bdefine_\w*method|\bmethod\b|_method\b|\bto_proc\b/ #: Regexp
    WORDS = /\b(?:#{WATCHED.join("|")})\b/ #: Regexp

    # A literal that may give a name that the text does not show: an escape,
    # or a name in parts.
    HIDDEN = /\\|#{Outline::SPLIT_LITERAL}/ #: Regexp

    # The calls that hand two values to the block they take, so that the
    # name of a mixer in its place mixes one into the other.
    PAIRED = [*Folds::NAMES, :each_with_object].freeze #: Array[Symbol]

    # The calls above and Symbol#to_proc, which run a method on values they
    # hold. A text that spells the name of one apart from a call of it, as
    # `method(:reduce)` does, may run it anywhere with any name.
    RUNS = [*PAIRED, :to_proc].freeze #: Array[Symbol]

    # The calls that ask about a name and run nothing by it.
    ASKS = %i[== != === eql? equal? include? member? key? has_key? respond_to? method_defined? instance_methods].freeze #: Array[Symbol]

    # A block argument of one of the names.
    BLOCKED = /&\s*:["']?(?:#{WATCHED.join("|")})\b/ #: Regexp

    # Any text that may hand a name to a call that runs it.
    HANDS = /:["']?(?:#{WATCHED.join("|")})\b|\b(?:#{RUNS.join("|")})\b|\btry!?[\s(]+["']/ #: Regexp

    ANY_MIXIN = "def __mixes_in(to, mod) = to.prepend(mod); " #: String

    # @rbs @names: Hash[Symbol, Symbol]
    # @rbs @open: Set[String]
    # @rbs @shown: Hash[String, String]
    # @rbs @lists: ListPrepends
    # @rbs @files: FileTemplates
    # @rbs @asked: AskedMethods
    # @rbs @keys: RequestKeys
    # @rbs @bodies: StringBodies
    # @rbs @idle: Set[Prism::Node]

    # evaluations is what the booted app says of the strings (Facts).
    # @rbs texts: Hash[String, String]
    # @rbs evaluations: Hash[String, Array[String]]
    #: (Hash[String, String], ?Hash[String, Array[String]]) -> void
    def initialize(texts, evaluations = {})
      @names = {}
      @open = Set.new
      @shown = {}
      @bodies = StringBodies.new(evaluations)
      texts = shown(texts)
      @lists = ListPrepends.new(texts)
      @files = FileTemplates.new(texts)
      @asked = AskedMethods.new(texts)
      @keys = RequestKeys.new(texts)
      trees = texts.filter_map { |path, text| [path, Prism.parse(text).value] if text.valid_encoding? && text.match?(HINT) && text.match?(WORDS) } #: Array[[String, Prism::Node]]
      trees.each { |path, tree| read(path, tree) }
      # A name may be given to a name of the app's own.
      size = nil #: Integer?
      until size == @names.size
        size = @names.size
        texts.each do |path, text|
          read(path, Prism.parse(text).value) if text.match?(HINT) && gives?(text)
        end
      end
      @idle, trees = idle(texts)
      texts.each { |path, text| handed(path, trees[path] || Prism.parse(text).value) if text.valid_encoding? && text.match?(HANDS) }
    end

    # The texts with Ruby's names in place of the app's. The same object
    # where the app gives none and hides none. lists is false for a reader
    # that hands the texts on to a checker, which knows none of the words that
    # ListPrepends, FileTemplates, and AskedMethods write.
    # @rbs texts: Hash[String, String]
    # @rbs lists: bool
    #: (Hash[String, String], ?lists: bool) -> Hash[String, String]
    def plain(texts, lists: true)
      texts = shown(texts)
      texts = texts.to_h { |path, text| [path, plain_text(path, text)] } unless @names.empty? && @open.empty?
      lists ? @asked.plain(@files.plain(@lists.plain(texts))) : texts
    end

    # The checker's calls with the names that the texts of #plain have.
    # @rbs calls: Array[Parameters::Call]
    #: (Array[Parameters::Call]) -> Array[Parameters::Call]
    def called(calls) = @lists.called(calls)

    private

    # The block arguments that name one of Ruby's methods and run nothing
    # (BlockSymbols), with the trees they stand in.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> [Set[Prism::Node], Hash[String, Prism::Node]]
    def idle(texts)
      return [Set.new, {}] if texts.none? { |_, text| text.valid_encoding? && text.match?(BLOCKED) }

      trees = texts.filter_map { |path, text| [path, Prism.parse(text).value] if text.valid_encoding? } #: Array[[String, Prism::Node]]
      [BlockSymbols.new(trees) { WATCHED.include?(Literal.symbol(_1)) }.idle, trees.to_h]
    end

    # The texts with each of Ruby's names written out.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, String]
    def shown(texts)
      texts = @bodies.plain(texts)
      changed = texts.filter_map do |path, text|
        next unless text.valid_encoding? && text.match?(HIDDEN)

        out = @shown[text] ||= written_out(text)
        [path, out] unless out == text
      end
      changed.empty? ? texts : texts.merge(changed.to_h)
    end

    # The lines stay where they were: a literal over several lines keeps
    # its line ends after the name, in parentheses.
    # @rbs text: String
    #: (String) -> String
    def written_out(text)
      edits = [] #: Array[[Prism::Location, String]]
      nodes = [Prism.parse(text).value] #: Array[Prism::Node]
      nodes.each do |node|
        name = literal(node)
        unless name && WATCHED.include?(name)
          nodes.concat(node.compact_child_nodes)
          next
        end
        next if node.slice.include?(name.name)

        at = node.location
        ends = "\n" * (at.end_line - at.start_line)
        edits << [at, ends.empty? ? ":#{name}" : "(:#{name}#{ends})"]
      end
      edits.empty? ? text : edited(text, edits)
    end

    # @rbs text: String
    # @rbs edits: Array[[Prism::Location, String]]
    #: (String, Array[[Prism::Location, String]]) -> String
    def edited(text, edits)
      # The offsets are bytes.
      bytes = text.b
      edits.sort_by { -_1.first.start_offset }.each { |at, name| bytes[at.start_offset...at.end_offset] = name.b }
      bytes.force_encoding(text.encoding)
    end

    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> String
    def plain_text(path, text)
      if gives?(text)
        edits = [] #: Array[[Prism::Location, String]]
        nodes = [Prism.parse(text).value] #: Array[Prism::Node]
        in_sight = mixer_spelled?(nodes[0])
        nodes.each do |node|
          case node
          when Prism::AliasMethodNode then next
          when Prism::CallNode
            if (at = node.message_loc) && (name = @names[node.name])
              edits << [at, name.name]
            end
            sent = sent_names(node)
            sent.each do |each|
              name = literal(each)
              edits << [each.location, ":#{@names.fetch(name)}"] if name && @names.key?(name)
            end
            @open << path if runs_a_name?(node)
            # The arguments of a call that gives a name are read in read.
            sent = node.arguments&.arguments || [] if names_method?(path, node, in_sight)
            nodes.concat(node.compact_child_nodes.flat_map { _1.is_a?(Prism::ArgumentsNode) ? _1.arguments - sent : [_1] })
          else
            # Any other place that holds one of the names, such as a list
            # that a send reads, may lead to a call that is not put back.
            @open << path if (name = literal(node)) && @names.key?(name)
            nodes.concat(node.compact_child_nodes)
          end
        end
        text = edited(text, edits)
      end
      @open.include?(path) ? "#{ANY_MIXIN}#{text}" : text
    end

    # The arguments that name the methods a call comes to, as both of
    # `relay(:relay, :attach, Shelf)` do where relay is another name of send.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[Prism::Node]
    def sent_names(node)
      meant = original(node.name) || node.name
      (node.arguments&.arguments || []).take_while do |argument|
        next false unless by_name?(meant) && (sent = literal(argument))

        meant = original(sent) || sent
        true
      end
    end

    # Whether a call runs a string that holds one of the names.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def runs_a_name?(node)
      return false unless ClosedWorld::STRING_EVALS.include?(node.name)

      code = node.arguments&.slice or return false
      @names.each_key.any? { code.include?(_1.name) }
    end

    # Whether a text may call by one of the app's names.
    # @rbs text: String
    #: (String) -> bool
    def gives?(text) = text.valid_encoding? && (@names.each_key.any? { text.include?(_1.name) } || (@names.any? && text.match?(HIDDEN)))

    # @rbs path: String
    # @rbs tree: Prism::Node
    #: (String, Prism::Node) -> void
    def read(path, tree)
      in_sight = mixer_spelled?(tree)
      nodes = [[tree, false]] #: Array[[Prism::Node, bool]]
      nodes.each do |node, named|
        case node
        when Prism::AliasMethodNode then give(path, literal(node.new_name), [literal(node.old_name)])
        when Prism::CallNode
          named = names_method?(path, node, in_sight)
          kept(path, node) unless named
          ran(path, node)
        end
        node.compact_child_nodes.each { nodes << [_1, named] unless named && _1.is_a?(Prism::ArgumentsNode) }
      end
    end

    # Reads a call of NAMERS, by its name or through a send. An alias of a
    # computed method counts where the text spells a mixer (in_sight).
    # @rbs path: String
    # @rbs node: Prism::CallNode
    # @rbs in_sight: bool
    #: (String, Prism::CallNode, bool) -> bool
    def names_method?(path, node, in_sight)
      name = node.name
      arguments = node.arguments&.arguments || []
      if by_name?(name) && (first = arguments.first) && (sent = literal(first))
        name = sent
        arguments = arguments.drop(1)
      end
      return false unless NAMERS.include?(name)

      return delegated(path, arguments) if name == :delegate

      olds = arguments.flat_map { spelled(_1) }
      given = case name
              when :alias_method, :define_method, :define_singleton_method then arguments.first
              else arguments[2]
              end
      new = given && literal(given)
      olds -= [new]
      if olds.any? { original(_1) } then give(path, new, olds)
      elsif name == :alias_method && !(arguments[1] && literal(arguments[1])) && in_sight then @open << path
      end
      true
    end

    # `delegate :extend, to: :shelf, prefix: true` makes shelf_extend.
    # @rbs path: String
    # @rbs arguments: Array[Prism::Node]
    #: (String, Array[Prism::Node]) -> bool
    def delegated(path, arguments)
      old = arguments.filter_map { literal(_1) }.select { original(_1) }
      last = arguments.last
      return true if old.empty? || !last.is_a?(Prism::KeywordHashNode)

      keys = last.elements.filter_map { |pair| [literal(pair.key), pair.value] if pair.is_a?(Prism::AssocNode) }.to_h
      prefix = keys[:prefix]
      return true if prefix.nil? && last.elements.all?(Prism::AssocNode)
      return true if prefix.is_a?(Prism::FalseNode)

      word = prefix.is_a?(Prism::TrueNode) ? keys[:to] : prefix
      word = word && literal(word)
      old.each { |each| give(path, word && Literal.symbol("#{word}_#{each}"), [each]) }
      true
    end

    # A mixer kept as an object, as `HOW = Shelf.method(:extend)`, may be
    # called with any module, from anywhere, and a send with any name.
    # @rbs path: String
    # @rbs node: Prism::CallNode
    #: (String, Prism::CallNode) -> void
    def kept(path, node)
      first = node.arguments&.arguments&.first
      held = if ClosedWorld::METHOD_OBJECTS.include?(node.name) then first && literal(first)
             elsif node.name == :to_proc then node.receiver && literal(node.receiver)
             end
      meant = held && original(held)
      @open << path if meant && (ClosedWorld::MIXERS.include?(meant) || ClosedWorld::SENDS.include?(meant))
    end

    # Opens a text that hands the name of a mixer to a call that may run it.
    # The other names of a mixer count wherever a text holds them already
    # (plain_text).
    # @rbs path: String
    # @rbs tree: Prism::Node
    #: (String, Prism::Node) -> void
    def handed(path, tree)
      callables = ComputedNames.new(Set.new, Set.new)
      keys = @keys.reads(tree)
      read = Set.new.compare_by_identity #: Set[Prism::Node]
      nodes = [[tree, tree]] #: Array[[Prism::Node, Prism::Node]]
      nodes.each do |node, within|
        within = node if node.is_a?(Prism::DefNode)
        return @open << path if node.is_a?(Prism::CallNode) && !keys.include?(node) && hands?(node, within, callables)
        return @open << path if (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && !read.include?(node) && RUNS.include?(literal(node))

        # hands? reads a send of one of these names by its arguments.
        if node.is_a?(Prism::CallNode) && (ClosedWorld::SENDS + ClosedWorld::TRIES).include?(original(node.name) || node.name)
          first = node.arguments&.arguments&.first
          read << first if first && literal(first) != :to_proc
        end
        node.compact_child_nodes.each { nodes << [_1, within] }
      end
    end

    # @rbs node: Prism::CallNode
    # @rbs within: Prism::Node
    # @rbs callables: ComputedNames
    #: (Prism::CallNode, Prism::Node, ComputedNames) -> bool
    def hands?(node, within, callables)
      name = original(node.name) || node.name
      arguments = node.arguments&.arguments || []
      block = node.block
      if ClosedWorld::SENDS.include?(name) || ClosedWorld::TRIES.include?(name)
        first = arguments.first
        sent = first && literal(first)
        # The readers know a send of a mixer's name, and none by a try.
        return true if sent && ClosedWorld::TRIES.include?(name) && ClosedWorld::MIXERS.include?(sent)

        # `Shelf.send(loud ? :include : :extend, Loud)` picks one. A name in
        # parentheses is one that this class has written out.
        alone = first.body.body.first if first.is_a?(Prism::ParenthesesNode) && first.body.is_a?(Prism::StatementsNode) && first.body.body.one?
        return true if first && sent.nil? && !(alone && literal(alone)) && spelled(first).any? { ClosedWorld::MIXERS.include?(_1) }

        name = sent if sent
        arguments = arguments.drop(1)
      end
      if block.is_a?(Prism::BlockArgumentNode)
        value = block.expression
        given = value && literal(value)
        return true if given ? WATCHED.include?(given) && !@idle.include?(block) : PAIRED.include?(name) && !callables.callable?(value, within)
      end
      return true if Folds::NAMES.include?(name) && Folds.names(arguments, block).any? { |each| (given = literal(each)).nil? || WATCHED.include?(given) }

      # kept reads a method object, and read a call that gives a name.
      return false if ASKS.include?(name) || NAMERS.include?(name) || ClosedWorld::METHOD_OBJECTS.include?(name)

      arguments.any? { |each| each.is_a?(Prism::SymbolNode) && (given = literal(each)) && ClosedWorld::MIXERS.include?(given) }
    end

    # Code in a string that Ruby runs, whose aliases are the app's too.
    # @rbs path: String
    # @rbs node: Prism::CallNode
    #: (String, Prism::CallNode) -> void
    def ran(path, node)
      return unless ClosedWorld::STRING_EVALS.include?(node.name)

      first = node.arguments&.arguments&.first
      if first.is_a?(Prism::StringNode)
        read(path, Prism.parse(first.unescaped).value) if first.unescaped.match?(HINT)
      elsif first.is_a?(Prism::InterpolatedStringNode) && first.slice.match?(/\balias/) && first.slice.match?(WORDS)
        @open << path
      end
    end

    # @rbs path: String
    # @rbs new: Symbol?
    # @rbs olds: Array[Symbol?]
    #: (String, Symbol?, Array[Symbol?]) -> void
    def give(path, new, olds)
      old = olds.compact.filter_map { original(_1) }.first or return
      # A copy that keeps the name says nothing new. A name that is no word,
      # such as `<<`, cannot be put back in a call, and one that has a
      # meaning already, as `send` in `alias send extend`, may mean either.
      return if new == old

      if new.nil? || WATCHED.include?(new) || !new.match?(/\A[A-Za-z_]\w*[?!]?\z/) || @names.fetch(new, old) != old then @open << path
      else @names[new] = old
      end
    end

    # The method of Ruby that a name means, where it is one to put back.
    # @rbs name: Symbol
    #: (Symbol) -> Symbol?
    def original(name) = PUT_BACK.include?(name) ? name : @names[name]

    # The names an argument spells, in an array or in a call that gives a
    # method object too.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Symbol]
    def spelled(node)
      found = [] #: Array[Symbol]
      nodes = [node] #: Array[Prism::Node]
      nodes.each do |each|
        next if each.is_a?(Prism::BlockNode)

        (name = literal(each)) && found << name
        nodes.concat(each.compact_child_nodes)
      end
      found
    end

    # Whether the text holds the name of a mixer as a value, as
    # `%i[extend include].each { alias_method "my_#{_1}", _1 }` does. A key
    # of a hash, such as the `include:` of as_json, is no such value.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> bool
    def mixer_spelled?(tree)
      nodes = [tree] #: Array[Prism::Node]
      nodes.each do |node|
        return true if (name = literal(node)) && ClosedWorld::MIXERS.include?(name)

        nodes.concat(node.is_a?(Prism::AssocNode) ? [node.value] : node.compact_child_nodes)
      end
      false
    end

    # @rbs name: Symbol
    #: (Symbol) -> bool
    def by_name?(name) = ClosedWorld::SENDS.include?(name) || ClosedWorld::METHOD_OBJECTS.include?(name)

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Symbol?
    def literal(node)
      text = Outline.spelled(node)
      Literal.symbol(text) if text
    end
  end
end
