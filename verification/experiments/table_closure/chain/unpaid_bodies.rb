# frozen_string_literal: true

require_relative "external_roots"
require_relative "base_premises"

module Chain
  class UnpaidBodies
    def self.kind(body)
      return :control if body && ResponseRoute.nodes(body).any? { |node| Prism::ReturnNode === node }
      return :literal if BasePremises.tags(body)
      tail = body.body.last if Prism::StatementsNode === body
      case tail
      when Prism::CallNode then :call
      when Prism::InstanceVariableReadNode, Prism::LocalVariableReadNode then :read
      else :complex
      end
    end

    def self.classify_body(body,_tree) = kind(body)

    def self.inspect_token(table,dir,token,gem_dir)
      owner = JSON.parse(token.delete_prefix("external:")).first
      _,key,info = FieldLookup.first(table,owner)
      return :unknown unless key == owner && info.last == owner.last
      path,line,name = info
      return :unknown unless path.match?(%r{\A/runbox/(app|gems)/})
      root = path.start_with?("/runbox/gems/") ? gem_dir : File.join(dir,"app")
      file = File.join(root,path.split("/",4).last)
      return :unknown unless File.file?(file) && File.realpath(file).start_with?(File.realpath(root)+"/")
      tree = Prism.parse_file(file)
      return :unknown unless tree.success?
      defs = ResponseRoute.nodes(tree.value).grep(Prism::DefNode).select { |n| n.name.to_s == name && n.location.start_line == line }
      defs.one? ? classify_body(defs.first.body,tree.value) : :unknown
    end

    def self.report(data,projects,tables,dirs,gems)
      counts = Hash.new(0)
      gains = Hash.new { |h,k| h[k] = Set.new }
      chosen = nil
      PaidLimits.measure(data,nil) { |keys| chosen = keys }
      data.each_with_index do |(graph,ids,extra,_,missing),i|
        paid = chosen.filter_map { |j,key| key if i == j }.to_set
        model = Minimum.new(graph)
        known = model.close(paid)
        groups = (extra - paid).group_by { |token| inspect_token(tables[i],dirs[i],token,gems[i]) }
        groups[:readable] = groups.except(:unknown).values.flatten
        groups[:all] = (extra - paid).to_a
        groups.each do |key,tokens|
          counts[key] += tokens.size
          gain = (model.close(paid | tokens) - known) & (ids - missing)
          gains[key].merge(gain.map { |id| [i,id] })
        end
      end
      masks = CohortCurve.masks(gains.fetch(:all),projects)
      gains.each { |key,ids| p [key,counts[key],CohortCurve.counts(ids,masks)] }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  quads = ARGV.each_slice(4).to_a
  runs = quads.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  tables = quads.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::UnpaidBodies.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),quads.map { _1[1] },tables,quads.map { _1[2] },quads.map(&:last))
end
