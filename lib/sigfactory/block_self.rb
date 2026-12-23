# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"

module Sigfactory
  # The blocks that run with the self around them, by what the checker says
  # the call reaches, so that an instance variable such a block writes is a
  # write on the object of the method that holds it. Any other block may run
  # with another self: whoever gets the block as an object can hand it to
  # instance_exec or define_method. Pure: a text and the calls the checker
  # found in, offsets of blocks out. It knows Prism and nothing of the
  # checker, Rails, or files.
  module BlockSelf
    # A call with a literal block that writes an instance variable: the line
    # the call starts on, its name, and where the block starts. One line may
    # hold two calls of a name, which the checker's line does not tell
    # apart, so such calls are left out.
    Site = Data.define(
      :line, #: Integer
      :name, #: String
      :offset #: Integer
    )

    # The methods of Ruby's own that call their block with `yield`, or keep
    # it and call it, and that give the block to no code as an object. The
    # ones that change self (instance_eval, define_method, Class.new) are
    # not here, nor are the ones that give the block back (proc, lambda,
    # Hash.new, whose default_proc is the block).
    LISTS = %w[each each_with_index each_with_object each_slice each_cons each_entry reverse_each map flat_map collect_concat filter_map
               select filter reject partition group_by sort_by min_by max_by sum count find detect find_index inject reduce any? all?
               none? one? to_h zip take_while drop_while].freeze #: Array[String]
    CORE = {
      "Array" => LISTS + %w[each_index map! select! filter! reject! keep_if delete_if index rindex uniq fill fetch delete cycle],
      "Hash" => LISTS + %w[each_pair each_key each_value transform_values transform_keys transform_values! transform_keys! select!
                           filter! reject! keep_if delete_if fetch delete merge update],
      "Enumerable" => LISTS,
      "Integer" => %w[times upto downto],
      "Kernel" => %w[tap then loop fork],
      "Thread::Mutex" => %w[synchronize],
      "Monitor" => %w[synchronize],
      "Thread" => %w[.new .start .fork]
    }.freeze #: Hash[String, Array[String]]

    # The calls of a text whose literal block writes an instance variable.
    # @rbs text: String
    #: (String) -> Array[Site]
    def self.sites(text)
      return [] unless text.include?("@")

      found = [] #: Array[Site]
      lines = Hash.new(0) #: Hash[[Integer, String], Integer]
      nodes = [Prism.parse(text).value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::CallNode)

        line = node.location.start_line
        lines[[line, node.name.to_s]] += 1
        block = node.block
        next unless block.is_a?(Prism::BlockNode) && !Outline.ivar_writes(block, bodies: false).empty?

        found << Site.new(line:, name: node.name.to_s, offset: block.location.start_offset)
      end
      found.select { lines[[_1.line, _1.name]] == 1 }
    end

    # Calls that may hand a method's own block on, or run a string that does.
    HANDS = (Outline::OTHER_SELF + %i[binding eval method public_method instance_method send __send__ public_send]).freeze #: Array[Symbol]

    # The methods of the texts that do no more with their block than `yield`
    # to it, as "Owner#name" or "Owner.name" with no leading colons. A yield
    # keeps the self that the block was written with. The def takes no block
    # parameter, forwards nothing with `...` or `super`, and runs nothing
    # that may, and it is the one definition of its name in the texts, so no
    # subclass, module, or object answers the name with another body.
    # @rbs texts: Hash[String, String]
    # @rbs definitions: Array[Redefined::Definition]
    #: (Hash[String, String], Array[Redefined::Definition]) -> Set[String]
    def self.yielders(texts, definitions)
      found = Set.new #: Set[String]
      return found if definitions.any? { _1.names.nil? && !_1.label.start_with?("prepend", "load of a computed path") }

      texts.each do |path, text|
        next unless text.include?("yield")

        nodes = [Prism.parse(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          next unless node.is_a?(Prism::DefNode) && yields_alone?(node)

          named = definitions.select { ClosedWorld.gives?(_1, node.name.to_s) }
          one = named.first
          next unless named.size == 1 && one && one.path == path && one.offset == node.location.start_offset

          (one.owners || []).each { found << "#{_1.delete_prefix("::")}#{one.singleton ? "." : "#"}#{node.name}" }
        end
      end
      found
    end

    # @rbs definition: Prism::DefNode
    #: (Prism::DefNode) -> bool
    def self.yields_alone?(definition)
      parameters = definition.parameters
      return false if parameters && (parameters.block || parameters.keyword_rest.is_a?(Prism::ForwardingParameterNode))

      yields = false
      nodes = [definition.body].compact #: Array[Prism::Node]
      nodes.each do |node|
        return false if node.is_a?(Prism::SuperNode) || node.is_a?(Prism::ForwardingSuperNode)
        return false if node.is_a?(Prism::CallNode) && HANDS.include?(node.name)

        yields ||= node.is_a?(Prism::YieldNode)
        nodes.concat(node.compact_child_nodes)
      end
      yields
    end

    # The places of the sites whose every call reaches a method of CORE or
    # one of yielding (yielders), by
    # path. held says of a class of Ruby's own and a name whether code
    # outside Ruby may give the name another body there, and doubted holds
    # the lines where a definition of the app may answer in its place.
    # @rbs sites: Hash[String, Array[Site]]
    # @rbs calls: Array[Parameters::Call]
    # @rbs held: Set[String]
    # @rbs doubted: Set[[String, Integer]]
    # @rbs yielding: Set[String]
    #: (Hash[String, Array[Site]], Array[Parameters::Call], Set[String], Set[[String, Integer]], ?yielding: Set[String]) -> Hash[String, Set[Integer]]
    def self.kept(sites, calls, held, doubted, yielding: Set.new)
      wanted = sites.flat_map { |path, found| found.map { [path, _1.line, _1.name] } }.to_set #: Set[[String, Integer, String]]
      seen = calls.select { wanted.include?([_1.path, _1.line, _1.name]) }.group_by { [_1.path, _1.line, _1.name] } #: Hash[[String, Integer, String], Array[Parameters::Call]]
      found = {} #: Hash[String, Set[Integer]]
      sites.each do |path, each|
        each.each do |site|
          reaching = seen.fetch([path, site.line, site.name], []) #: Array[Parameters::Call]
          next if reaching.empty? || doubted.include?([path, site.line])
          next unless reaching.all? { |call| call.kind == "typed" && !call.reached.empty? && call.reached.all? { core?(_1, held) || yielding.include?(_1.delete_prefix("::")) } }

          (found[path] ||= Set.new) << site.offset
        end
      end
      found
    end

    # @rbs method: String
    # @rbs held: Set[String]
    #: (String, Set[String]) -> bool
    def self.core?(method, held)
      match = method.match(/\A::(?<owner>[\w:]+)(?<side>[#.])(?<name>.+)\z/) or return false
      name = match[:side] == "." ? ".#{match[:name]}" : match[:name].to_s

      CORE.fetch(match[:owner].to_s, []).include?(name) && !held.include?("#{match[:owner]}#{match[:side]}#{match[:name]}") && !held.include?(match[:owner].to_s)
    end
  end
end
