# frozen_string_literal: true

require_relative "joint_definitions"
require_relative "base_premises"

module Chain
  class JointTails
    def self.shape(body)
      return :control if body && ResponseRoute.nodes(body).any? { |n| Prism::ReturnNode === n }
      return :literal if BasePremises.tags(body)
      tail = body.body.last if Prism::StatementsNode === body
      case tail
      when Prism::CallNode then :call
      when Prism::SelfNode then :self
      when Prism::InstanceVariableReadNode,Prism::LocalVariableReadNode then :read
      else :other end
    end

    def self.lookup(info,dir,gems)
      path,line,name = info
      root = path.start_with?("/runbox/gems/") ? gems : File.join(dir,"app")
      file = File.join(root,path.split("/",4).last)
      return :unknown unless File.file?(file) && File.realpath(file).start_with?(File.realpath(root)+"/")
      tree = Prism.parse_file(file)
      return :unknown unless tree.success?
      defs = ResponseRoute.nodes(tree.value).grep(Prism::DefNode).select { |n| n.name.to_s == name && n.location.start_line == line }
      defs.one? ? shape(defs.first.body) : :unmatched
    end

    def self.report(data,runs,projects,tables,dirs,gems)
      groups = Hash.new { |h,k| h[k] = Set.new }
      JointDefinitions.report(data,runs,projects,tables) do |i,id,entries|
        shapes = entries.map { |entry| lookup(entry,dirs[i],gems[i]) }.uniq.sort
        groups[shapes] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
    end
  end
end
if $PROGRAM_NAME == __FILE__
  quads = ARGV.each_slice(4).to_a
  runs = quads.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  tables = quads.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::JointTails.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),runs,quads.map { _1[1] },tables,quads.map { _1[2] },quads.map(&:last))
end
