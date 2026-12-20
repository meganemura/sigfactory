# frozen_string_literal: true

require_relative "dispatch_audit"

module VerifiedChanges
  module DirectInputs
    module_function

    # Names select conditional obligations only. Runtime dispatch must
    # independently establish the exact implementation before reuse.
    CONTRACTS = { join: [6, "Array#join"], strip: [2, "String#strip"],
                  gsub: [4, "String#gsub"] }.freeze
    MODELS = DispatchAudit::MODELS + ["CallerInput"]

    def producer(arg)
      return nil unless arg.is_a?(Prism::CallNode) && arg.receiver && !arg.safe_navigation?
      return nil if arg.receiver.is_a?(Prism::ConstantReadNode) || arg.receiver.is_a?(Prism::ConstantPathNode)
      # Rails path helpers return Pathname, whose join has a different contract.
      if arg.name == :join && arg.receiver.is_a?(Prism::CallNode) &&
         %i[root public_path].include?(arg.receiver.name) && %w[Rails ::Rails].include?(arg.receiver.receiver&.slice)
        return nil
      end
      contract = CONTRACTS[arg.name]
      return nil unless contract
      # A single pattern without a block returns an Enumerator.
      if arg.name == :gsub
        values = arg.arguments&.arguments || []
        return nil unless values.size == 2 || (values.one? && arg.block.is_a?(Prism::BlockNode))
        return nil if values.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
      end
      contract
    end

    def scan(file)
      tree = Prism.parse_file(file)
      raise "parse failure in #{file}" unless tree.success?
      rows = []
      GeneratedConstructors.walk(tree.value) do |call, parents|
        next unless call.is_a?(Prism::CallNode) && call.arguments && !call.safe_navigation?
        method = parents.reverse.find { _1.is_a?(Prism::DefNode) }
        next unless method
        args = call.arguments.arguments
        next if args.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::KeywordHashNode) ||
                            _1.is_a?(Prism::ForwardingArgumentsNode) }
        args.each_with_index do |arg, index|
          contract = producer(arg)
          next unless contract
          rows << { caller: method.name, self_call: call.receiver.is_a?(Prism::SelfNode), callee: call.name, line: arg.message_loc.start_line,
                    offset: arg.message_loc.start_offset, position: index, arity: args.length,
                    argument_offsets: args.map { _1.location.start_offset }, result_offset: arg.location.start_offset,
                    producer: contract.last, id: contract.first, type: "String" }
        end
      end
      rows
    end

    def verify(rows)
      return if rows.empty?
      code = +"import CallerInput\nopen CallerInput\n"
      rows.each_with_index do |row, i|
        args = row.fetch(:argument_offsets).map.with_index do |offset, j|
          offset == row.fetch(:result_offset) ? ".result" : ".other #{j}"
        end
        code << "def input#{i} := direct [#{args.join(', ')}] #{row.fetch(:position)} #{row.fetch(:id)} (by decide)\n"
        code << "#print axioms input#{i}\n"
      end
      Constructor.verify(code, models: MODELS)
    end

    def observed(data, file)
      candidates = DirectInputs.scan(file).select do |site|
        site[:line] == data[:line] && site[:producer] == data[:producer] &&
          site[:caller].to_s == data.fetch(:caller).to_s && site[:callee].to_s == data.fetch(:callee).to_s &&
          site[:self_call] && site[:arity] == 1
      end
      raise "ambiguous or missing direct input" unless candidates.one?
      id = candidates.first.fetch(:id)
      term = "⟨⟨[.body #{id}], 0⟩, #{Integer(data.fetch(:returned))}, #{Integer(data.fetch(:argument))}⟩"
      [id, term]
    end

    def replay(file, edges)
      raise "no observed inputs" if edges.empty?
      code = +"import CallerInput\nopen CallerInput\n"
      edges.each_with_index do |data, i|
        id, term = observed(data, file)
        code << "def replay#{i} := forwarded (id := #{id}) (e := #{term}) (by decide)\n"
        code << "#print axioms replay#{i}\n"
      end
      Constructor.verify(code, models: MODELS)
      edges.size
    end

    def report(root)
      files = Dir.glob("{app,lib}/**/*.rb", base: root).sort
      raise ArgumentError, "no Ruby files under app or lib" if files.empty?
      rows = files.flat_map { |path| scan(File.join(root, path)).map { _1.merge(file: path) } }
      verify(rows)
      { files: files.size, conditional: rows.size, by_contract: rows.map { _1[:producer] }.tally,
        requires: "normal return from the named core definition and ordinary positional delivery",
        sites: rows }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Usage: ruby direct_inputs.rb APP" unless ARGV.one?
  puts JSON.pretty_generate(VerifiedChanges::DirectInputs.report(ARGV.first))
end
