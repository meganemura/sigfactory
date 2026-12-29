# frozen_string_literal: true

require_relative "paired_evidence"
require_relative "pinned_dispatch"

module Chain
  class PairedBodies < PinnedDispatch
    def self.shape(node)
      return :unmatched unless node
      return :empty unless node.body
      return :control unless Prism::StatementsNode === node.body
      return :explicit if ResponseRoute.nodes(node.body).any? { |part| Prism::ReturnNode === part }
      tail = node.body.body.last
      case tail
      when Prism::CallNode
        return :constructor if tail.name == :new
        tail.receiver ? :send : :implicit
      else tail.type
      end
    end

    def self.generator(calls)
      names = calls.map(&:name)
      return :attribute_batch if names.include?(:batch) && names.include?(:generated_attribute_methods)
      return :association_batch if names.include?(:batch) && names.include?(:generated_association_methods)
      %i[proc delegate mattr_accessor attr_accessor].find { |name| names.include?(name) } || :call_line
    end

    def reason(key,info)
      path,line,_ = info
      return :unverified_version unless self.class.pinned?(path,@lock)
      file = File.realpath(File.join(@root,path.delete_prefix("/runbox/gems/")))
      return :unreadable unless file.start_with?(@root + "/")
      @trees ||= {}
      tree = @trees[file] ||= Prism.parse_file(file)
      return :parse unless tree.success?
      nodes = ResponseRoute.nodes(tree.value).select { |n| n.location.start_line == line }
      return :owner_or_duplicate if nodes.grep(Prism::DefNode).any? { |n| n.name.to_s == key.last }
      return :other_def if nodes.any? { |n| Prism::DefNode === n }
      calls = nodes.grep(Prism::CallNode)
      return self.class.generator(calls) unless calls.empty?
      :other
    rescue SystemCallError
      :unreadable
    end

    def self.memo_shape(tail,tree)
      rhs = tail.value
      if Prism::BeginNode === rhs && !rhs.rescue_clause && !rhs.ensure_clause && !rhs.else_clause
        rhs = rhs.statements&.body&.last
      end
      kind = if Prism::CallNode === rhs && rhs.name == :new
               :new
             else
               rhs&.type
             end
      other = ResponseRoute.nodes(tree).select do |part|
        part.type.to_s.match?(/\Ainstance_variable_.*(?:write|target)_node\z/) &&
          part.name == tail.name && part.location.start_offset != tail.location.start_offset
      end
      writes = other.map do |part|
        next :unknown unless Prism::InstanceVariableWriteNode === part
        case part.value
        when Prism::NilNode, Prism::FalseNode then :reset
        when Prism::CallNode then part.value.name == :new ? :construction : :send
        else part.value.type
        end
      end
      [kind,writes.uniq.sort]
    end

    def memo(node,path)
      file = File.realpath(File.join(@root,path.delete_prefix("/runbox/gems/")))
      return :unknown unless file.start_with?(@root + "/")
      @trees ||= {}
      tree = @trees[file] ||= Prism.parse_file(file)
      self.class.memo_shape(node.body.body.last,tree.value)
    rescue SystemCallError
      :unknown
    end

    def self.report(data,runs,tables,pairs)
      readers = pairs.map { |root,project| new(root,project) }
      counts = Hash.new(0)
      contracts = Hash.new { |h,k| h[k] = Set.new }
      PairedEvidence.report(data,runs,tables) do |i,token|
        key = JSON.parse(token.delete_prefix("external:")).first
        owner,eigen,name = key
        info = tables[i].dig(owner.delete_prefix("::"),eigen ? "own" : "methods",name)
        node = readers[i].body(key,info)
        kind = node ? shape(node) : readers[i].reason(key,info)
        kind = readers[i].memo(node,info.first) if kind == :instance_variable_or_write_node
        contracts[kind] << [i,token]
        counts[kind] += 1
      end
      p counts,contracts.transform_values(&:size)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  tables = ENV.fetch("EAGER_DIRS").split(File::PATH_SEPARATOR).map do |dir|
    JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules")
  end
  Chain::PairedBodies.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),runs,tables,pairs)
end
