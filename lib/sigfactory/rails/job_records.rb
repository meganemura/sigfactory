# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"
require "set"

module Sigfactory
  # Pure: the text of a job's class in, the blocks of `around_perform` that
  # put a record in the place of the id a job was handed out. Performed asks
  # it, and then gives such an argument the type that `perform` gets, and not
  # the one of the call.
  #
  #     around_perform do |job, block|
  #       repo_or_id = job.arguments[0]
  #       repo = repo_or_id.is_a?(Integer) ? Repo.find(repo_or_id) : repo_or_id
  #       job.arguments[0] = repo
  #       block.call
  #     end
  #
  # It lists the one shape it reads, with an if or a ternary, and leaves
  # every other block out: Performed then takes a write of an argument as a
  # change it cannot follow, as before. The write has to run before anything
  # names the block that goes on to `perform`, and each local has one value.
  #
  # A job that code makes with no argument and only sends `perform` to runs
  # no such block, as a test does. performed_alone names the lines of those.
  #
  # Whether the app runs the block around the job, and what `find` gives, is
  # the caller's to know. It knows Prism and nothing of files or Rails.
  module JobRecords
    # A block that replaces the argument at a place: an object of the class
    # by the record that the model finds by it, and anything else by itself.
    # line is where the block opens, as Ruby says where a block is written.
    Swap = Data.define(
      :line, #: Integer
      :written, #: Integer -- the line of the write
      :at, #: Integer
      :id, #: String -- the class of an id, "::Integer" or "::String"
      :model #: String -- the constant as the text writes it
    )

    # The classes of an id that no other value here is an object of.
    IDS = { "Integer" => "::Integer", "::Integer" => "::Integer", "String" => "::String", "::String" => "::String" }.freeze #: Hash[String, String]

    # What may write a local by its name.
    FRAMES = /\b(?:binding|eval|instance_eval|instance_exec|local_variable_set)\b/ #: Regexp

    # @rbs text: String
    #: (String) -> Array[Swap]
    def self.scan(text)
      return [] unless text.include?("around_perform")

      result = Trees.of(text)
      return [] unless result.success?

      found = [] #: Array[Swap]
      queue = [result.value] #: Array[Prism::Node]
      while (node = queue.pop)
        queue.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::ClassNode)

        body = node.body
        next unless body.is_a?(Prism::StatementsNode)

        body.body.each { |statement| (swap = swap(statement)) && found << swap }
      end
      found
    end

    # A job that puts itself in the queue again, or runs itself, whatever
    # made it.
    AGAIN = /\bretry_job\b|(?<![.\w:&])(?:self\.)?(?:enqueue|perform_now)\b(?!:)/ #: Regexp

    # What reads a variable by its name.
    BY_NAME = /\b(?:instance_variable_get|instance_variables|instance_values|binding|eval|instance_eval)\b/ #: Regexp

    # The places, as path and line, where a `new` with no argument makes an
    # object that only gets `perform`: `PackJob.new.perform(order)`, or an
    # instance variable of a test that is written so and only sent perform.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Set[[String, Integer]]
    def self.performed_alone(texts)
      found = Set.new #: Set[[String, Integer]]
      return found if texts.each_value.any? { again?(_1) }

      texts.each do |path, text|
        next unless text.include?(".perform")

        result = Trees.of(text)
        next unless result.success?

        made = Hash.new { |hash, line| hash[line] = [] } #: Hash[Integer, Array[bool]]
        kept = Hash.new { |hash, name| hash[name] = true } #: Hash[Symbol, bool]
        writes = [] #: Array[[Symbol, Integer]]
        queue = [[result.value, nil]] #: Array[[Prism::Node, Prism::Node?]]
        while (node, parent = queue.pop)
          node.compact_child_nodes.each { queue << [_1, node] }
          case node
          when Prism::CallNode
            next unless node.name == :new

            line = node.location.start_line
            to = parent.is_a?(Prism::InstanceVariableWriteNode) && parent
            writes << [to.name, line] if to
            made[line] << (node.arguments.nil? && node.block.nil? && (to || performs?(parent, node)) ? true : false)
          when Prism::InstanceVariableWriteNode then kept[node.name] = false unless parent.is_a?(Prism::StatementsNode) && (value = node.value).is_a?(Prism::CallNode) && value.name == :new
          when Prism::InstanceVariableReadNode then kept[node.name] = false unless performs?(parent, node) || (parent.is_a?(Prism::DefNode) && node.equal?(parent.receiver))
          when Prism::InstanceVariableTargetNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode then kept[node.name] = false
          end
        end
        lines = made.select { |_, all| all == [true] }.keys
        lines -= writes.reject { |name, _| kept[name] && !text.match?(BY_NAME) && texts.none? { |other, one| other != path && one.scrub.match?(/#{Regexp.escape(name.to_s)}\b/) } }.map(&:last)
        lines.each { found << [path, _1] }
      end
      found
    end

    # Whether a job may run itself in the text. Prose of a comment runs none.
    # @rbs text: String
    #: (String) -> bool
    def self.again?(text)
      return false unless text.scrub.match?(AGAIN)

      result = Trees.of(text)
      return true unless result.success?

      code = text.b
      result.comments.each { |comment| code[comment.location.start_offset, comment.location.length] = " " * comment.location.length }
      code.match?(AGAIN)
    end

    # @rbs call: Prism::Node?
    # @rbs receiver: Prism::Node
    #: (Prism::Node?, Prism::Node) -> bool
    def self.performs?(call, receiver) = call.is_a?(Prism::CallNode) && call.name == :perform && receiver.equal?(call.receiver)

    # @rbs call: Prism::Node
    #: (Prism::Node) -> Swap?
    def self.swap(call)
      return unless call.is_a?(Prism::CallNode) && call.name == :around_perform && call.receiver.nil? && call.arguments.nil?

      block = call.block
      return unless block.is_a?(Prism::BlockNode) && (body = block.body).is_a?(Prism::StatementsNode) && !block.slice.match?(FRAMES)

      job, rest = names(block.parameters)
      return unless job && rest

      statements = body.body
      line, at, value = written(statements, job)
      return unless line && at && value

      ahead = statements.take_while { _1.location.start_line != line }
      kept = local_write(ahead, value) or return
      id, model, given = chosen(kept.value)
      return unless id && model && given

      first = local_write(ahead.take_while { !_1.equal?(kept) }, given) or return
      return unless first.value.is_a?(Prism::CallNode) && place(first.value, job, :[]) == at
      return unless once?(body, [value, given], [job, rest]) && ahead.none? { reads?(_1, rest) } && count(body, given) == 3

      Swap.new(line: block.location.start_line, written: line, at:, id:, model:)
    end

    # The names of a block's two parameters, the job and what goes on.
    # @rbs parameters: Prism::Node?
    #: (Prism::Node?) -> Array[Symbol]
    def self.names(parameters)
      given = parameters.parameters if parameters.is_a?(Prism::BlockParametersNode) && parameters.locals.empty?
      return [] unless given && given.compact_child_nodes.size == 2 && given.requireds.size == 2

      found = given.requireds.filter_map { _1.name if _1.is_a?(Prism::RequiredParameterNode) }
      found.uniq.size == 2 ? found : []
    end

    # The one statement that writes an argument of the job from a local, with
    # its line, the place, and the local.
    # @rbs statements: Array[Prism::Node]
    # @rbs job: Symbol
    #: (Array[Prism::Node], Symbol) -> [Integer, Integer, Symbol]?
    def self.written(statements, job)
      writes = statements.filter_map do |statement|
        next unless statement.is_a?(Prism::CallNode) && (at = place(statement, job, :[]=))

        value = statement.arguments&.arguments&.last
        next unless value.is_a?(Prism::LocalVariableReadNode)

        [statement.location.start_line, at, value.name] #: [Integer, Integer, Symbol]
      end
      writes.first if writes.size == 1
    end

    # The place that `job.arguments[0]` names, by the call given.
    # @rbs call: Prism::CallNode
    # @rbs job: Symbol
    # @rbs name: Symbol
    #: (Prism::CallNode, Symbol, Symbol) -> Integer?
    def self.place(call, job, name)
      list = call.receiver
      return unless call.name == name && list.is_a?(Prism::CallNode) && list.name == :arguments && list.arguments.nil? && list.block.nil?
      return unless list.receiver.is_a?(Prism::LocalVariableReadNode) && list.receiver.name == job

      given = call.arguments&.arguments.to_a
      index = given.first
      index.value if index.is_a?(Prism::IntegerNode) && index.value >= 0 && given.size == (name == :[] ? 1 : 2) && call.block.nil?
    end

    # The class of an id, the model that finds the record, and the local that
    # both ways read, of `id.is_a?(Integer) ? Repo.find(id) : id`.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> [String, String, Symbol]?
    def self.chosen(node)
      return unless node.is_a?(Prism::IfNode) && node.statements && (otherwise = node.subsequent).is_a?(Prism::ElseNode)

      test = node.predicate
      return unless test.is_a?(Prism::CallNode) && test.name == :is_a? && (given = test.receiver).is_a?(Prism::LocalVariableReadNode)

      id = IDS[test.arguments&.arguments&.first&.slice.to_s]
      found = only(node.statements)
      return unless id && found.is_a?(Prism::CallNode) && found.name == :find && found.block.nil? && ((model = found.receiver).is_a?(Prism::ConstantReadNode) || model.is_a?(Prism::ConstantPathNode))

      [found.arguments&.arguments, [only(otherwise.statements)]].each do |values|
        return unless values && values.size == 1 && (value = values.first).is_a?(Prism::LocalVariableReadNode) && value.name == given.name
      end
      [id, model.slice, given.name]
    end

    # @rbs statements: Prism::StatementsNode?
    #: (Prism::StatementsNode?) -> Prism::Node?
    def self.only(statements) = statements && statements.body.size == 1 ? statements.body.first : nil

    # @rbs statements: Array[Prism::Node]
    # @rbs name: Symbol
    #: (Array[Prism::Node], Symbol) -> Prism::LocalVariableWriteNode?
    def self.local_write(statements, name)
      found = statements.find { _1.is_a?(Prism::LocalVariableWriteNode) && _1.name == name }
      found if found.is_a?(Prism::LocalVariableWriteNode)
    end

    # Whether each of the locals is written once in all of the block, and no
    # parameter ever. A block's own parameter of the name counts as a write.
    # @rbs body: Prism::Node
    # @rbs locals: Array[Symbol]
    # @rbs parameters: Array[Symbol]
    #: (Prism::Node, Array[Symbol], Array[Symbol]) -> bool
    def self.once?(body, locals, parameters)
      writes = Hash.new(0) #: Hash[Symbol, Integer]
      each(body) do |node|
        case node
        when Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode,
             Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode, Prism::BlockLocalVariableNode
          writes[node.name] += 1
        when Prism::RestParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode
          name = node.name
          writes[name] += 1 if name
        end
      end
      locals.all? { writes[_1] == 1 } && parameters.none? { writes[_1].positive? }
    end

    # @rbs body: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> Integer
    def self.count(body, name)
      found = 0
      each(body) { found += 1 if _1.is_a?(Prism::LocalVariableReadNode) && _1.name == name }
      found
    end

    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def self.reads?(node, name) = count(node, name).positive?

    # @rbs node: Prism::Node
    # @rbs &block: (Prism::Node) -> void
    #: (Prism::Node) { (Prism::Node) -> void } -> void
    def self.each(node, &block)
      queue = [node] #: Array[Prism::Node]
      while (one = queue.pop)
        yield one
        queue.concat(one.compact_child_nodes)
      end
    end
    private_class_method :again?, :performs?, :swap, :names, :written, :place, :chosen, :only, :local_write, :once?, :count, :reads?, :each
  end
end
