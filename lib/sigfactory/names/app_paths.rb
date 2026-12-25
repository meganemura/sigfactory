# frozen_string_literal: true
# rbs_inline: enabled

# The file of the app that a value in its code names, by the path from the
# app's root: `Rails.root.join("script/reset")`,
# `File.expand_path("../reset", __dir__)`, or `"#{Rails.root}/script/reset"`.
#
# Pure: a text's tree and the node of the value in, the path or nil out. It
# knows Prism and nothing of files, Steep, or Rails, and does not say
# whether the file is there. That `Rails.root` gives the folder of the app
# is what a value of a library stands on (Contracts::LIBRARY_VALUES): the
# caller says which names the app defines itself, and one of those settles
# no path.

require "pathname"
require "prism"
require_relative "given_names"

module Sigfactory
  class AppPaths
    # What stands for the app's root in a path. No file name holds it, so
    # what is put together from another folder never looks like the app's.
    ROOT = "\0" #: String

    # What a text may call on `Rails` with no change to the folder it says.
    # Any other call may stub it or give it methods, so this names what is
    # left alone.
    READS = %i[root env application configuration cache logger groups public_path version gem_version autoloaders backtrace_cleaner error event deprecator
               env= cache= logger= backtrace_cleaner=].to_set.freeze #: Set[Symbol]
    # The classes whose methods put a path together, and those methods.
    MAKERS = %w[File Pathname].freeze #: Array[String]
    JOINERS = %i[join expand_path dirname to_s to_path new].to_set.freeze #: Set[Symbol]
    # The calls that give a class or its own object methods.
    OPENERS = %i[extend include prepend singleton_class class_eval class_exec module_eval module_exec instance_eval instance_exec define_method
                 define_singleton_method alias_method remove_method undef_method send __send__ public_send].to_set.freeze #: Set[Symbol]
    # The calls of a test that put another body in place of a method's.
    STUBS = %i[stub stubs expects receive receive_messages receive_message_chain should_receive stub_any_instance].to_set.freeze #: Set[Symbol]

    # The words that RSpec puts such a call behind, and those that name the
    # object it is for.
    SAYS = %i[to not_to to_not].to_set.freeze #: Set[Symbol]
    FOR = %i[allow expect allow_any_instance_of expect_any_instance_of].to_set.freeze #: Set[Symbol]

    # What Rails.root is read through, by the name that gives each. A text
    # may only read one of them or set an option of it: any other use may
    # give the configuration a root of its own.
    THROUGH = %i[application configuration config].to_set.freeze #: Set[Symbol]
    # The calls on one that give it methods, or hand it to other code.
    HANDS = (OPENERS + STUBS + (GivenNames::KEEPERS - %i[name to_s inspect in?]) + %i[instance_variable_set class any_instance root= config= configuration=]).freeze #: Set[Symbol]
    # The names that say, as a symbol or a string that a call is given, that
    # the call may change what a path stands on.
    NAMED = [*MAKERS, "Rails", "__dir__"].to_set.freeze #: Set[String]
    ROOTS = %i[root config configuration application].to_set.freeze #: Set[Symbol]

    # The names of the methods and constants that the trees define, and of
    # the writers they call. `Rails`, `File`, and `Pathname` are among them
    # too where a text may give one of them other methods without opening
    # it: a def on it, a stub, `class << Rails`, or `allow(Rails)`. So is
    # `Rails` where a text may move the root of its configuration. A class
    # that `class Shelf::File` opens is found by `File` alone only in the body
    # of Shelf or where Shelf is mixed in, so the name counts only where a
    # text does more with Shelf than name what is in it or call it.
    #: (Array[Prism::Node]) -> Set[String]
    def self.defined(trees)
      found = trees.reduce(Set.new) { |all, tree| all.merge(Trees.once(tree, :defined) { defined_in(tree) }) } #: Set[String]
      within = found.grep(/::/).map { _1.split("::") }
      return found if within.empty?

      spaces = trees.flat_map { |tree| Trees.once(tree, :spaces) { spaces(tree) }.to_a }.to_set
      found.merge(within.filter_map { |space, name| name if spaces.include?(space) })
    end

    # The names of the constants that a text may open, mix in, or hand on, and
    # those that a symbol or a string may name.
    #: (Prism::Node) -> Set[String]
    def self.spaces(tree)
      quiet = Set.new.compare_by_identity #: Set[Prism::Node?]
      Trees.nodes(tree).each_with_object(Set.new) do |node, found| #$ Set[String]
        case node
        when Prism::ConstantPathNode
          quiet << node.parent
          found << node.name.to_s unless quiet.include?(node)
        when Prism::CallNode then quiet << node.receiver unless HANDS.include?(node.name)
        when Prism::ConstantReadNode then found << node.name.to_s unless quiet.include?(node)
        # Under a second name it may be Object, whose constants are Ruby's own.
        when Prism::ConstantWriteNode, Prism::ConstantTargetNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode then found << node.name.to_s
        when Prism::ConstantPathWriteNode then found << node.target.name.to_s
        when Prism::SymbolNode, Prism::StringNode then found << node.unescaped.split("::").last.to_s if node.unescaped.valid_encoding? && node.unescaped.match?(/\A[A-Z:][\w:]*\z/)
        end
      end
    end
    private_class_method :spaces

    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Set[String]
    def self.defined_in(tree)
      found = Set.new #: Set[String]
      # The stubs that a text writes for a constant that is not one of MAKERS.
      elsewhere = Set.new.compare_by_identity #: Set[Prism::Node]
      started = Set.new.compare_by_identity #: Set[Prism::Node?]
      Trees.nodes(tree).each do |node|
        elsewhere.merge(stubs_of_another(node)) if node.is_a?(Prism::CallNode)
        case node
        when Prism::ConstantWriteNode, Prism::ConstantTargetNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode
          found << node.name.to_s
          # Under a name of its own a stub of it says nothing of the class.
          found.merge(MAKERS & [top(node.value)]) unless node.is_a?(Prism::ConstantTargetNode)
        when Prism::ConstantPathWriteNode then found << node.target.name.to_s
        when Prism::ConstantPathTargetNode then found << node.name.to_s
        when Prism::ClassNode, Prism::ModuleNode
          path = node.constant_path
          space = path.parent if path.is_a?(Prism::ConstantPathNode)
          name = path.slice.split("::").last.to_s
          found << ((space.is_a?(Prism::ConstantReadNode) || space.is_a?(Prism::ConstantPathNode)) && space.name != :Object ? "#{space.name}::#{name}" : name)
          found << "Rails" if roots?(node)
        when Prism::SingletonClassNode then found << top(node.expression).to_s
        when Prism::DefNode
          found << node.name.to_s
          found << top(node.receiver).to_s
        when Prism::CallNode, Prism::CallTargetNode
          found << node.name.to_s if node.is_a?(Prism::CallTargetNode) || node.attribute_write?
          found.merge(changed(node)) if node.is_a?(Prism::CallNode) && !elsewhere.include?(node)
        end
        started << node.arguments if node.is_a?(Prism::CallNode) && starts?(node)
        found << "Rails" if hands_rails?(node) || (!started.include?(node) && hands_through?(node))
      end
      found.delete("")
      found
    end
    private_class_method :defined_in

    # The calls that stub a method of the constant that the text names there:
    # `allow(StoryImage).to receive(:new).with(one)`, `Mailer.stubs(:new)`,
    # and a stub that only runs the method as it was, on any constant.
    #: (Prism::CallNode) -> Array[Prism::Node]
    def self.stubs_of_another(call)
      on = call.receiver
      return STUBS.include?(call.name) && another?(on) ? [call] : [] unless SAYS.include?(call.name)
      stub = call.arguments&.arguments&.first
      return [] unless on.is_a?(Prism::CallNode) && FOR.include?(on.name) && on.receiver.nil? && on.arguments&.arguments&.size == 1 && (another?(on.arguments&.arguments&.first) || as_it_was?(stub))

      chain = [stub] #: Array[Prism::Node?]
      chain.each { |each| chain << each.receiver if each.is_a?(Prism::CallNode) }
      chain.compact
    end

    # Whether a stub is `receive(:join).and_call_original` and no more.
    #: (Prism::Node?) -> bool
    def self.as_it_was?(stub)
      stub.is_a?(Prism::CallNode) && stub.name == :and_call_original && stub.arguments.nil? && stub.block.nil? &&
        (start = stub.receiver).is_a?(Prism::CallNode) && start.name == :receive && start.receiver.nil? && start.block.nil?
    end

    # Whether the node is a constant by another name than `Rails` and MAKERS.
    #: (Prism::Node?) -> bool
    def self.another?(node) = (node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)) && !["Rails", *MAKERS].include?(node.slice.split("::").last.to_s)

    # The name of a constant at the top, nil for any other node.
    #: (Prism::Node?) -> String?
    def self.top(node)
      node.slice.delete_prefix("::") if node.is_a?(Prism::ConstantReadNode) || (node.is_a?(Prism::ConstantPathNode) && node.parent.nil?)
    end

    # The names of `Rails` and MAKERS that a call may give other methods.
    #: (Prism::CallNode) -> Array[String]
    def self.changed(call)
      on = top(call.receiver)
      return ["Rails"] if on == "Rails" && !READS.include?(call.name)

      given = call.arguments&.arguments || []
      return ["Rails"] if (OPENERS.include?(call.name) || STUBS.include?(call.name)) && spelled(given).any? { ROOTS.include?(_1.to_s.delete_suffix("=").to_sym) }

      named = spelled(given).map { _1.to_s.delete_prefix("::") }.select { NAMED.include?(_1) }
      return named unless named.empty?
      return MAKERS & [on] if on && OPENERS.include?(call.name)
      return MAKERS & given.map { top(_1) } if call.name == :refine

      STUBS.include?(call.name) && spelled(given).any? { JOINERS.include?(_1) } ? MAKERS : []
    end

    # The names that the arguments of a stub spell.
    #: (Array[Prism::Node]) -> Array[Symbol]
    def self.spelled(given)
      given.flat_map do |node|
        case node
        when Prism::SymbolNode, Prism::StringNode then node.unescaped.valid_encoding? ? [node.unescaped.to_sym] : []
        when Prism::KeywordHashNode, Prism::HashNode then spelled(node.elements.filter_map { _1.key if _1.is_a?(Prism::AssocNode) })
        else []
        end
      end
    end

    # Whether the node is what Rails.root is read through: `Rails.application`,
    # `Rails.configuration`, the `config` of one of them, or what `tap` gives.
    #: (Prism::Node?) -> bool
    def self.through?(node)
      return false unless node.is_a?(Prism::CallNode) && node.arguments.nil?
      return through?(node.receiver) if node.name == :tap && node.block
      return false unless THROUGH.include?(node.name)

      top(node.receiver) == "Rails" || through?(node.receiver)
    end

    # Whether the node does more with it than read a value of it or set one:
    # it gives it methods, or hands it to other code. An app may open
    # `class << Rails.application` for methods of its own.
    #: (Prism::Node) -> bool
    def self.hands_through?(node)
      held = node.compact_child_nodes.select { through?(_1) }
      # A statement whose value nothing takes.
      held &= [node.body.last] if node.is_a?(Prism::StatementsNode)
      return false if held.empty? || (node.is_a?(Prism::SingletonClassNode) && !defines_root?(node.body))
      return true unless node.is_a?(Prism::CallNode) || node.is_a?(Prism::CallOrWriteNode) || node.is_a?(Prism::CallAndWriteNode) || node.is_a?(Prism::CallOperatorWriteNode) || node.is_a?(Prism::CallTargetNode)

      held != [node.receiver] || (node.is_a?(Prism::CallNode) && HANDS.include?(node.name) && !(node.name == :tap && only_reads?(node.block)))
    end

    # Whether a block with one parameter does no more with it than read a
    # value of it or set one.
    #: (Prism::Node?) -> bool
    def self.only_reads?(block)
      return false unless block.is_a?(Prism::BlockNode) && (given = block.parameters).is_a?(Prism::BlockParametersNode)

      names = given.locals.map(&:name) + (given.parameters&.compact_child_nodes || []).map { _1.is_a?(Prism::RequiredParameterNode) ? _1.name : nil }
      name = names.first
      return false if names.size != 1 || name.nil?

      nodes = [block.body].compact #: Array[Prism::Node]
      nodes.none? do |node|
        nodes.concat(node.compact_child_nodes)
        held = node.compact_child_nodes.select { _1.is_a?(Prism::LocalVariableReadNode) && _1.name == name }
        !held.empty? && !(node.is_a?(Prism::CallNode) && held == [node.receiver] && !HANDS.include?(node.name))
      end
    end

    # Whether the class or module defines a method that Rails.root is read
    # through, where the application or its configuration may answer it. An
    # app has a `config` of its own in a class that is neither.
    #: (Prism::ClassNode | Prism::ModuleNode) -> bool
    def self.roots?(node)
      (node.is_a?(Prism::ModuleNode) || node.constant_path.slice.match?(/Rails|Application\z|Engine\z|Railtie\z|Configuration\z/)) && defines_root?(node.body)
    end

    # Whether the call only starts the app, as `run Rails.application` does in
    # a rackup file, or gives it to a session of Rails' own integration tests.
    #: (Prism::CallNode) -> bool
    def self.starts?(call)
      call.receiver.nil? ? call.name == :run : call.name == :new && call.receiver&.slice.to_s.delete_prefix("::") == "ActionDispatch::Integration::Session"
    end

    # Whether a body defines one of ROOTS, in no class or module within it.
    #: (Prism::Node?) -> bool
    def self.defines_root?(body)
      nodes = [body].compact #: Array[Prism::Node]
      nodes.any? do |each|
        nodes.concat(each.compact_child_nodes) unless each.is_a?(Prism::DefNode) || each.is_a?(Prism::ClassNode) || each.is_a?(Prism::ModuleNode)
        each.is_a?(Prism::DefNode) && ROOTS.include?(each.name)
      end
    end

    # Whether the node hands `Rails` itself to other code, which may change
    # it: anywhere but as the receiver of a call or the space of a constant.
    #: (Prism::Node) -> bool
    def self.hands_rails?(node)
      return false if node.is_a?(Prism::ConstantPathNode) || node.is_a?(Prism::DefinedNode) || node.is_a?(Prism::ModuleNode)

      held = node.compact_child_nodes.select { top(_1) == "Rails" }
      held -= [node.receiver] if node.is_a?(Prism::CallNode) || node.is_a?(Prism::CallTargetNode) || node.is_a?(Prism::CallOrWriteNode) || node.is_a?(Prism::CallAndWriteNode)
      !held.empty?
    end

    # @rbs @path: String?
    # @rbs @program: Prism::Node?
    # @rbs @own: ^(String) -> bool
    # @rbs @linked: bool
    # @rbs @locals: (^(Symbol) -> Array[Prism::Node]?)?
    # @rbs @following: Set[Symbol]

    # path is the text's own, and program its tree. own says whether a text
    # of the app defines a method or a constant of a name. linked says that
    # some of the texts are run through a link. locals gives the values that
    # the text gives a local, nil where one is not shown.
    # @rbs path: String?
    # @rbs program: Prism::Node?
    # @rbs own: ^(String) -> bool
    # @rbs linked: bool
    # @rbs locals: (^(Symbol) -> Array[Prism::Node]?)?
    #: (String?, Prism::Node?, own: ^(String) -> bool, ?linked: bool, ?locals: (^(Symbol) -> Array[Prism::Node]?)?) -> void
    def initialize(path, program, own:, linked: false, locals: nil)
      @path = path
      @program = program
      @own = own
      @linked = linked
      @locals = locals
      @following = Set.new
    end

    # The path from the app's root that a value gives, nil where the text
    # does not settle it. A path that starts at no known folder depends on
    # where the process runs, or on Ruby's load path.
    #: (Prism::Node?) -> String?
    def placed(node) = cleaned(resolve(node))

    #: (String?) -> String?
    def cleaned(path)
      path && path.valid_encoding? && path.start_with?("#{ROOT}/") && path.count(ROOT) == 1 ? Pathname(path.delete_prefix("#{ROOT}/").squeeze("/")).cleanpath.to_s : nil
    end

    # The text of a path, with ROOT for the app's root, nil where a part of
    # it is not shown, or starts at the root of the file system or at home.
    #: (Prism::Node?) -> String?
    def resolve(node)
      case node
      when Prism::StringNode then node.unescaped.valid_encoding? && !node.unescaped.start_with?("/", "~") ? node.unescaped : nil
      when Prism::InterpolatedStringNode then together(node.parts.each_with_index.map { |part, index| index.positive? && part.is_a?(Prism::StringNode) ? part.unescaped : resolve(part) })&.join
      when Prism::EmbeddedStatementsNode
        body = node.statements&.body || []
        resolve(body.first) if body.size == 1
      when Prism::LocalVariableReadNode
        # `path = "#{path}/x"` reads itself.
        return nil unless @following.add?(node.name)

        values = @locals&.call(node.name) || []
        found = resolve(values.first) if values.size == 1
        @following.delete(node.name)
        found
      # A file run through a link has the path of the link, and a script's
      # own path may start at the folder it was started from.
      when Prism::SourceFileNode then @linked || @path.nil? || moves? ? nil : "#{ROOT}/#{@path}"
      when Prism::CallNode then node.block || node.safe_navigation? ? nil : joined(node)
      end
    end

    private

    # The path that a call puts together.
    #: (Prism::CallNode) -> String?
    def joined(node)
      given = node.arguments&.arguments || []
      receiver = node.receiver
      return given.empty? && root?(receiver) ? ROOT : nil if node.name == :root
      return node.name == :__dir__ && !@own.("__dir__") && (path = @path) ? "#{ROOT}/#{File.dirname(path)}" : nil if receiver.nil?

      paths = together(given.map { resolve(_1) })
      return nil if paths.nil?

      if %w[File ::File].include?(receiver&.slice) then @own.("File") ? nil : of_file(node.name, paths)
      elsif @own.("Pathname") then nil
      elsif %i[to_s to_path].include?(node.name) then paths.empty? ? resolve(receiver) : nil
      elsif node.name == :join
        base = resolve(receiver)
        # Pathname#join starts again at an argument that is a whole path.
        paths.inject(base) { |path, part| part.start_with?(ROOT) ? part : "#{path}/#{part}" } if base&.start_with?(ROOT)
      end
    end

    # What a method of File makes of paths.
    #: (Symbol, Array[String]) -> String?
    def of_file(name, paths)
      case name
      when :join then paths.join("/") unless paths.empty?
      when :dirname then "#{paths.first}/.." if paths.size == 1 && paths.first&.start_with?(ROOT)
      when :expand_path
        path, base = paths
        path && (path.start_with?(ROOT) ? path : base && "#{base}/#{path}")
      end
    end

    # The parts, nil where one of them is not known.
    #: (Array[String?]) -> Array[String]?
    def together(parts) = parts.include?(nil) ? nil : parts.compact

    # Whether `root` on the receiver is the folder of the app: `Rails.root`,
    # or `root` in the body of the application's class.
    #: (Prism::Node?) -> bool
    def root?(receiver)
      return false if @own.("root=") || @own.("find_root")

      receiver.nil? ? @path == "config/application.rb" && !@own.("root") : %w[Rails ::Rails].include?(receiver.slice) && !@own.("Rails")
    end

    # Whether the text goes to another folder while it runs.
    #: () -> bool
    def moves?
      nodes = [@program].compact #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes.any? { _1.is_a?(Prism::CallNode) && %i[chdir cd].include?(_1.name) }
    end
  end
end
