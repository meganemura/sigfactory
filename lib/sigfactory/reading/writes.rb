# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../loaders"
require_relative "../trees"
require_relative "classes"
require_relative "compiled"
require_relative "sources"
require_relative "values"

module Sigfactory
  module Reading
    # Every place in the texts of the process that may write an instance
    # variable, by its name, with the class whose object it writes on. A name
    # that a text computes counts for every variable of the class it stands
    # in. One that it computes on an object no text shows is taken for
    # granted not to land on the app's (docs/open-questions/reading-bodies.md).
    # Compiled says which ones the compiled files of the libraries may write.
    class Writes
      # A write in a def or around one.
      # `on` is the class or module whose object is written on, in angle
      # brackets where it is that class itself, or nil where no text shows it.
      Site = Data.define(
        :on, #: String?
        :node, #: Prism::Node
        :kind, #: Symbol
        :definition, #: Prism::DefNode?
        :path, #: String
        :start #: String?
      )

      # Where the walk stands: `on` as for a site, `opened` where the body is
      # one of `class << self`.
      Stand = Data.define(
        :nesting, #: Array[String]
        :on, #: String?
        :opened, #: bool
        :definition, #: Prism::DefNode?
        :block #: bool
      )

      # Names whose methods run a block with the self that it was written
      # with, where every method of the process that has the name does so.
      ITERATES = %i[
        each each_with_index each_with_object map flat_map select reject times upto tap then synchronize each_pair each_value each_key
        each_slice inject reduce find open catch any? all? sum sort_by group_by fetch loop
      ].freeze #: Array[Symbol]
      WRITES = [Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode].freeze #: Array[singleton(Prism::Node)]
      SETS = %i[instance_variable_set remove_instance_variable].freeze #: Array[Symbol]
      MAKES = %i[attr_writer attr_accessor attr].freeze #: Array[Symbol]
      SENDS = %i[send public_send __send__].freeze #: Array[Symbol]
      HANDED = %w[instance_variable_set attr_writer attr_accessor].freeze #: Array[String]
      # The file filter sees bytes and the template filter sees characters.
      # Let Prism decide which non-ASCII names are valid in either case.
      VARIABLE = /@[a-z_[:^ascii:]][\w[:^ascii:]]*/i #: Regexp
      # A rescue target may follow the arrow on another line. Leave
      # comments and line continuations after the arrow to Prism.
      MAY_WRITE = /#{VARIABLE}\s*(?:[^\w\s]*=|,|\)|in\b|\\)|instance_variable|\battr_|\battr\b|=>\s*(?:@|#|\\|=begin)/i #: Regexp
      # A string that may be code that writes a variable.
      CODE = /#{VARIABLE}\s*[^\w\s]*=/i #: Regexp

      # @rbs @classes: Classes
      # @rbs @compiled: Compiled
      # @rbs @sources: Sources
      # @rbs @paths: Array[String]
      # @rbs @own: Set[String]
      # @rbs @pages: Array[String]
      # @rbs @quiet: Set[Symbol]?
      # @rbs @revived: bool?
      # @rbs @quiet_blocks: Set[Prism::Node]
      # @rbs @allocated: Set[String]?
      # @rbs @anything_allocated: bool
      # @rbs @withdrawn: Set[Symbol]
      # @rbs @named: Hash[Symbol, Array[Site]]
      # @rbs @computed: Array[Site]
      # @rbs @code: Array[[Site, String]]
      # @rbs @handed: Set[String] -- the classes whose text writes a computed name on self in a block
      # @rbs @indexed: bool

      # @rbs classes: Classes
      # @rbs sources: Sources
      # @rbs paths: Array[String] -- every text of the process
      # @rbs own: Set[String] -- those of the app
      # @rbs pages: Array[String] -- the code of the templates, which no path holds
      # @rbs withdrawn: Set[Symbol] -- the premises that do not hold (Premises)
      #: (Classes, Sources, paths: Array[String], own: Set[String], ?pages: Array[String], ?withdrawn: Set[Symbol]) -> void
      def initialize(classes, sources, paths:, own:, pages: [], withdrawn: Set.new)
        @withdrawn = withdrawn
        @classes = classes
        @compiled = Compiled.new(classes)
        @sources = sources
        @paths = paths
        @own = own
        @pages = pages
        @quiet = nil
        @revived = nil
        @quiet_blocks = Set.new.compare_by_identity
        @allocated = nil
        @anything_allocated = false
        @named = {}
        @computed = []
        @code = []
        @handed = Set.new
        @indexed = false
      end

      # The places that may write a variable of the name.
      # @rbs name: Symbol
      #: (Symbol) -> Array[Site]
      def of(name)
        index unless @indexed
        assigned = /#{Regexp.escape(name.to_s)}\s*(?:\|\||&&|[-+*\/])?=(?![=~>])/
        @named.fetch(name, []) + @computed.select { |site| name.to_s.start_with?(site.start.to_s) } + @code.filter_map { |site, text| site if text.match?(assigned) }
      end

      # Whether a class of the line writes on its objects by names that come
      # from elsewhere, as a view does with what a controller assigns, and the
      # app spells this one.
      # @rbs name: Symbol
      # @rbs line: Set[String]
      #: (Symbol, Set[String]) -> bool
      def handed?(name, line)
        index unless @indexed
        return false unless @handed.intersect?(line)

        word = /(?<!\w)#{Regexp.escape(name.to_s.delete_prefix("@"))}(?![\w?!])/
        # Files are read as bytes, while templates are already text.
        bytes = name.to_s.ascii_only? ? word : Regexp.new(word.source.b)
        @own.any? { text(_1).match?(bytes) } || @pages.any? { _1.match?(word) }
      end

      # Whether a compiled file may write the variable on an object with
      # these ancestors, which no text shows.
      # @rbs name: Symbol
      # @rbs line: Set[String]
      #: (Symbol, Set[String]) -> bool
      def compiled?(name, line) = @compiled.writes?(name, line)

      # Whether a text or a compiled file may build an object of the class
      # with no initialize.
      # @rbs name: String
      #: (String) -> bool
      def allocated?(name)
        found = (@allocated ||= allocated)
        @anything_allocated || found.intersect?(@classes.ancestors(name, false)) || found.intersect?(@classes.ancestors(name, true)) || @compiled.builds?(name)
      end

      # Whether a text of the app lets a loader build objects from data, with
      # whatever that data says in their variables.
      #: () -> bool
      def revived?
        return @revived == true unless @revived.nil?

        texts = @own.select { text(_1).match?(Loaders::MENTION) }
        owned = texts.empty? ? Set.new : @own.filter_map { @sources.tree(_1) }.map { Loaders.owned(_1) }.reduce(Set.new, :|) #: Set[String?]
        @revived = texts.any? { |path| @sources.tree(path)&.then { built?(_1, Loaders.new(owned)) } }
      end

      # @rbs node: Prism::Node
      # @rbs loaders: Loaders
      #: (Prism::Node, Loaders) -> bool
      def built?(node, loaders) = loaders.builds?(node) || node.compact_child_nodes.any? { built?(_1, loaders) }
      private :built?

      # Those of ITERATES that every method so named earns: it yields, calls
      # the block, or hands it on to such a name.
      #: () -> Set[Symbol]
      def quiet
        @quiet ||= @withdrawn.include?(:blocks) ? Set.new : begin
          places = {} #: Hash[Symbol, Set[[String, Integer, Symbol]]]
          @classes.rows.each_value do |row|
            [row.methods, row.own].each do |table|
              ITERATES.each do |name|
                place = table[name]
                (places[name] ||= Set.new) << place if place.is_a?(Array) && !place[0].start_with?("<internal:")
              end
            end
          end
          left = ITERATES.to_set
          loop do
            gone = left.select { |name| places.fetch(name, Set.new).any? { !hands_on?(_1, left) } }
            break if gone.empty?

            left -= gone
          end
          left
        end
      end

      # Whether the method does nothing with its block but run it, ask
      # whether there is one, or hand it to a call of these names.
      # @rbs place: [String, Integer, Symbol]
      # @rbs names: Set[Symbol]
      #: ([String, Integer, Symbol], Set[Symbol]) -> bool
      def hands_on?(place, names)
        found = @sources.at(place)
        return !found.is_a?(Unknown) unless found.is_a?(Sources::Def)

        block = found.node.parameters&.block&.name
        fine = Set.new.compare_by_identity #: Set[Prism::Node?]
        kept = Sources.any?(found.node) do |node|
          case node
          when Prism::CallNode
            next true if node.receiver.nil? && node.block.nil? && %i[proc lambda binding].include?(node.name)

            fine << node.receiver if %i[call nil? !].include?(node.name)
            handed = node.block
            next false unless handed.is_a?(Prism::BlockArgumentNode)

            known = names.include?(node.name)
            fine << handed.expression if known
            handed.expression.nil? && !known
          when Prism::IfNode, Prism::UnlessNode
            fine << node.predicate
            false
          when Prism::AndNode, Prism::OrNode
            fine << node.left
            false
          when Prism::ConstantReadNode then node.name == :Proc
          when Prism::LocalVariableReadNode then node.name == block && !fine.include?(node)
          else false
          end
        end
        !kept
      end
      private :hands_on?

      #: () -> void
      def index
        @indexed = true
        @paths.each do |path|
          next unless text(path).match?(MAY_WRITE)

          root = @sources.tree(path)
          read(path, root, Stand.new(nesting: [], on: "Object", opened: false, definition: nil, block: false)) if root
        end
        # A template runs on a view, which may be of any class with its helpers.
        nowhere = Stand.new(nesting: [], on: nil, opened: false, definition: nil, block: true)
        @pages.each { read("a template", Trees.parse(_1).value, nowhere) if _1.match?(MAY_WRITE) }
      end
      private :index

      # @rbs path: String
      #: (String) -> String
      def text(path)
        File.binread(path)
      rescue SystemCallError
        ""
      end
      private :text

      # @rbs path: String
      # @rbs node: Prism::Node
      # @rbs stand: Stand
      #: (String, Prism::Node, Stand) -> void
      def read(path, node, stand)
        case node
        when Prism::ClassNode, Prism::ModuleNode
          # The enclosing object evaluates the path and the superclass.
          read(path, node.constant_path, stand)
          read(path, node.superclass, stand) if node.is_a?(Prism::ClassNode) && node.superclass
          name = @classes.opened(node.constant_path.slice, stand.nesting)
          read(path, node.body, Stand.new(nesting: [node.constant_path.slice, *stand.nesting], on: name, opened: false, definition: nil, block: false)) if node.body
          return
        when Prism::SingletonClassNode
          read(path, node.expression, stand)
          # In a block, self may be another class, as in that of `included`.
          known = node.expression.is_a?(Prism::SelfNode) && stand.definition.nil? && !stand.opened && !stand.block
          read(path, node.body, stand.with(on: (stand.on if known), opened: known, definition: nil, block: false)) if node.body
          return
        when Prism::DefNode
          # The receiver runs now, defaults run with the body at the call.
          read(path, node.receiver, stand) if node.receiver
          inside = stand.with(on: written_on(node, stand), opened: false, definition: node, block: false)
          read(path, node.parameters, inside) if node.parameters
          read(path, node.body, inside) if node.body
          return
        when Prism::BlockNode, Prism::LambdaNode
          stand = stand.with(block: stand.block || !@quiet_blocks.include?(node) || stand.definition.nil?)
        when Prism::CallNode
          @quiet_blocks << node.block if node.block.is_a?(Prism::BlockNode) && quiet.include?(node.name)
          called(path, node, stand)
        when Prism::StringNode, Prism::InterpolatedStringNode
          @code << [site(path, node, :named, stand, nil), node.slice] if node.slice.match?(CODE)
        else
          (@named[(_ = node).name] ||= []) << site(path, node, :write, stand, here(stand)) if WRITES.include?(node.class)
        end
        # Avoid a temporary array for every node in the loaded libraries.
        # The Prism shipped with Ruby 3.4 only offers the array form.
        if node.respond_to?(:each_child_node)
          node.each_child_node { read(path, _1, stand) }
        else
          node.compact_child_nodes.each { read(path, _1, stand) }
        end
      end
      private :read

      # The class on whose objects a def in the place runs.
      # @rbs node: Prism::DefNode
      # @rbs stand: Stand
      #: (Prism::DefNode, Stand) -> String?
      def written_on(node, stand)
        return nil if stand.on.nil? || stand.definition || stand.block
        return "<#{stand.on}>" if stand.opened && node.receiver.nil?

        node.receiver ? ("<#{stand.on}>" if node.receiver.is_a?(Prism::SelfNode) && !stand.opened) : stand.on
      end
      private :written_on

      # The object that code in the place runs on: in a class body the class.
      # @rbs stand: Stand
      #: (Stand) -> String?
      def here(stand)
        return nil if stand.on.nil? || stand.block
        return stand.on if stand.definition

        "<#{stand.on}>" unless stand.opened
      end
      private :here

      # @rbs path: String
      # @rbs node: Prism::Node
      # @rbs kind: Symbol
      # @rbs stand: Stand
      # @rbs on: String?
      # @rbs start: String?
      #: (String, Prism::Node, Symbol, Stand, String?, ?start: String?) -> Site
      def site(path, node, kind, stand, on, start: nil) = Site.new(on: on, node: node, kind: kind, definition: stand.definition, path: path, start: start)
      private :site

      # @rbs path: String
      # @rbs node: Prism::CallNode
      # @rbs stand: Stand
      #: (String, Prism::CallNode, Stand) -> void
      def called(path, node, stand)
        name = node.name
        arguments = node.arguments&.arguments || []
        first = Sources.word(arguments.first)
        if SENDS.include?(name) && first && (SETS + MAKES).include?(first.to_sym)
          name = first.to_sym
          arguments = arguments.drop(1)
        elsif arguments.any? { HANDED.include?(Sources.word(_1)) }
          # `other.method(:instance_variable_set)` writes on the other.
          computed(path, node, stand, (here(stand) unless @own.include?(path)), nil)
        end
        return if arguments.empty?

        mine = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
        if MAKES.include?(name)
          # `attr_writer` in a class body writes on the objects of the class.
          on = if mine && !stand.definition && !stand.block && stand.on then stand.opened ? "<#{stand.on}>" : stand.on end
          arguments.each do |argument|
            word = Sources.word(argument)
            if word then (@named[:"@#{word}"] ||= []) << site(path, node, :writer, stand, on)
            else computed(path, node, stand, on, "@#{spelled(argument)}")
            end
          end
        elsif SETS.include?(name)
          on = here(stand) if mine
          word = Sources.word(arguments.first)
          if word then (@named[word.to_sym] ||= []) << site(path, node, :named, stand, on)
          else
            computed(path, node, stand, on, spelled(arguments.first))
            @handed << stand.on.to_s if mine && on.nil? && stand.on
          end
        end
      end
      private :called

      # @rbs path: String
      # @rbs node: Prism::Node
      # @rbs stand: Stand
      # @rbs on: String?
      # @rbs start: String?
      #: (String, Prism::Node, Stand, String?, String?) -> void
      def computed(path, node, stand, on, start)
        # On an object no text shows, a library's name counts where its start
        # is known, as "@current_#{scope}" in Devise's test helpers is, and
        # is taken for granted to miss the app's variables where nothing is.
        @computed << site(path, node, :computed, stand, on, start: start) if on || @own.include?(path) || start.to_s.size > 1 || @withdrawn.include?(:named_writes)
      end
      private :computed

      # What a name that is computed surely starts with.
      # @rbs node: Prism::Node?
      #: (Prism::Node?) -> String?
      def spelled(node)
        return nil unless node.is_a?(Prism::InterpolatedStringNode) || node.is_a?(Prism::InterpolatedSymbolNode)

        first = node.parts.first
        first.unescaped if first.is_a?(Prism::StringNode)
      end
      private :spelled

      # The classes whose text calls `allocate` on them, those of a class
      # method in angle brackets. One that the app calls on what no text shows
      # may be of any class.
      #: () -> Set[String]
      def allocated
        found = Set.new #: Set[String]
        @paths.each do |path|
          next unless text(path).match?(/\ballocate\b/)

          queue = [[@sources.tree(path), []]] #: Array[[Prism::Node?, Array[String]]]
          while (node, nesting = queue.shift)
            next unless node

            nesting = [node.constant_path.slice, *nesting] if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
            if node.is_a?(Prism::CallNode) && node.name == :allocate
              receiver = node.receiver
              name = if receiver.nil? || receiver.is_a?(Prism::SelfNode) then nesting.reverse.join("::")
              elsif receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode) then @classes.constant(receiver.slice, nesting)
              end
              if name.is_a?(String) && @classes.known?(name) then found << name << "<#{name}>"
              else @anything_allocated ||= @own.include?(path)
              end
            end
            # A name that is handed on, as in `map(&:allocate)` and `alias blank allocate`.
            if (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && node.unescaped == "allocate"
              name = nesting.reverse.join("::")
              if @own.include?(path) then @anything_allocated = true
              elsif @classes.known?(name) then found << name << "<#{name}>"
              end
            end
            node.compact_child_nodes.each { queue << [_1, nesting] }
          end
        end
        found
      end
      private :allocated
    end
  end
end
