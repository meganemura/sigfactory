# frozen_string_literal: true

require_relative "upstream_contracts"
require_relative "unpaid_bodies"

module Chain
  class ReceiverBodies < UnpaidBodies
    def self.kind(body)
      return :control if super == :control
      tail = body.body.last if Prism::StatementsNode === body
      memo = Prism::InstanceVariableOrWriteNode === tail
      tail = tail.value if memo
      if Prism::CallNode === tail && tail.name == :new &&
          [Prism::ConstantReadNode,Prism::ConstantPathNode].any? { |klass| klass === tail.receiver }
        return memo ? :memo_new : :new
      end
      memo ? :memo_other : super
    end

    def self.macro(_calls,_file,_line) = :other_call

    def self.inspect_token(table,dir,token,gem_dir)
      shape = super
      return shape unless shape == :unknown
      owner = JSON.parse(token.delete_prefix("external:")).first
      status,key,info = FieldLookup.first(table,owner)
      return status unless key
      return :mismatch unless key == owner && info.last == owner.last
      return :other_path unless info.first.start_with?("/runbox/")
      root = info.first.start_with?("/runbox/gems/") ? gem_dir : File.join(dir,"app")
      file = File.join(root,info.first.split("/",4).last)
      return :unreadable unless File.file?(file) && File.realpath(file).start_with?(File.realpath(root)+"/")
      tree = Prism.parse_file(file)
      return :parse_failure unless tree.success?
      calls = ResponseRoute.nodes(tree.value).grep(Prism::CallNode).select { |n| n.location.start_line == info[1] }.map(&:name)
      return :dynamic if (calls & %i[define_method define_singleton_method class_eval module_eval]).any?
      return :attribute if (calls & %i[attr_reader attr_accessor]).any?
      calls.empty? ? :no_call : macro(calls,file,info[1])
    end

    def self.report(data,runs,projects,tables,dirs,gems)
      groups = Hash.new { |h,k| h[k] = Set.new }
      cache = {}
      UpstreamContracts.report(data,runs,projects) do |i,id,roots,contracts|
        shapes = roots.map do |key|
          cache[[i,key]] ||= inspect_token(tables[i],dirs[i],key,gems[i])
        end.uniq
        groups[[shapes.sort,(contracts - roots).empty?]] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      p cache.values.tally
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  quads = ARGV.each_slice(4).to_a
  runs = quads.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  tables = quads.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::ReceiverBodies.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),runs,quads.map { _1[1] },tables,quads.map { _1[2] },quads.map(&:last))
end
