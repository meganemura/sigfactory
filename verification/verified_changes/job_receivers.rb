# frozen_string_literal: true

require_relative "rest_receivers"

module VerifiedChanges
  class JobReceivers < RestReceivers
    def self.origin(call, parents, expected)
      args = call.arguments&.arguments
      return :unsupported unless args&.one? && !call.block && !call.safe_navigation?
      arg = args.first
      method = parents.reverse.find { _1.is_a?(Prism::DefNode) }
      return :unsupported unless arg.is_a?(Prism::InstanceVariableReadNode) && method&.body.is_a?(Prism::StatementsNode)
      writes = []
      GeneratedConstructors.walk(method) do |n, _|
        next unless n.respond_to?(:name) && n.name == arg.name && n.type.to_s.match?(/write|target/)
        writes << n
      end
      w = writes.first
      return :ambiguous_write unless writes.one? && w.is_a?(Prism::InstanceVariableWriteNode) &&
                                     method.body.body.include?(w) && w.location.end_offset < call.location.start_offset
      value = w.value
      return :unknown_constructor unless value.is_a?(Prism::CallNode) && value.name == :new &&
                                         !value.safe_navigation? && !value.block
      unless value.receiver.is_a?(Prism::ConstantReadNode)
        yield method, value.receiver if block_given?
        return :indirect
      end
      value.receiver.name == expected ? :matching_constant : :different_constant
    end

    def self.inventory(root)
      jobs = Hash.new { |h, k| h[k] = [] }
      scan(root) do |method, call, parents, expected, required|
        owner = parents.grep(Prism::ClassNode).last
        next unless owner&.constant_path.is_a?(Prism::ConstantReadNode)
        trace(method, call, parents).each do |name, depth|
          jobs[owner.constant_path.name] << [expected, depth, required] if name == :perform
        end
      end
      counts = Hash.new(0)
      depths = []
      Dir.glob("{app,lib}/**/*.rb", base: root).each do |file|
        GeneratedConstructors.walk(Prism.parse_file(File.join(root, file)).value) do |call, parents|
          next unless call.is_a?(Prism::CallNode) && call.name == :perform_later &&
                      call.receiver.is_a?(Prism::ConstantReadNode) && jobs.key?(call.receiver.name)
          routes = jobs.fetch(call.receiver.name)
          if routes.one?
            expected, depth, required = routes.first
            result = origin(call, parents, expected) do |method, receiver|
              yield :indirect, method, receiver, expected if block_given?
            end
            yield :direct, required, depth if block_given? && result == :matching_constant
            counts[result] += 1
            depths << depth if result == :matching_constant
          else
            counts[:ambiguous_route] += 1
          end
        end
      end
      verify_jobs(depths)
      { app: File.basename(root), enqueue_sites: counts, conditional_depths: depths.tally }
    end

    def self.verify_jobs(depths)
      return if depths.empty?
      code = +"import JobReceiver\nopen JobReceiver\n"
      depths.each_with_index do |depth, i|
        frames = Array.new(depth) { |j| "v#{j}" }
        code << <<~LEAN
          theorem path#{i} (#{(frames + %w[a b]).join(' ')} : JobReceiver.Record) (f : Ref → Option JobReceiver.Record)
              (h : restore f (serialize a) = some b) (tail : List JobReceiver.Record) :
              ∃ x, RestReceiver.receiver ([#{frames.join(', ')}] ++ [b]) #{depth} tail = some x ∧
                serialize x = serialize a :=
            propagated a b f h [#{frames.join(', ')}] [] tail
        LEAN
      end
      Constructor.verify(code, models: ReaderContracts::MODELS + %w[StringifyDelta StringifyCaller RestReceiver JobReceiver])
    end
  end
end

if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::JobReceivers.inventory(_1) })
end
