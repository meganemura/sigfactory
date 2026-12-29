# frozen_string_literal: true

require_relative "inherited_roots"
require_relative "signed_inputs"

module Chain
  class PackageReturns < InheritedRoots
    def self.inventory(table,dir)
      base = File.realpath(dir) + "/"
      packages = Hash.new { |h,k| h[k] = Set.new }
      missing = 0
      table.each do |owner,entry|
        %w[methods own].each do |side|
          entry.fetch(side,{}).each do |name,info|
            path,_,actual = info
            next unless String === path && path.start_with?("/runbox/gems/") && name == actual
            file = File.join(base,path.delete_prefix("/runbox/gems/"))
            unless File.file?(file) && File.realpath(file).start_with?(base) && file.include?("/lib/")
              missing += 1
              next
            end
            packages[file.split("/lib/",2).first] << ["::#{owner}",side == "own",name]
          end
        end
      end
      signed = Set.new
      files = failed = with_sig = 0
      packages.each do |root,keys|
        paths = Dir.glob(File.join(root,"sig/**/*.rbs"))
        next if paths.empty?
        with_sig += 1
        files += paths.size
        index = SignedInputs.new
        next unless paths.all? { |f| File.realpath(f).start_with?(root + "/") }
        paths.each { |f| index.read(RBS::Parser.parse_signature(File.read(f)).last) }
        matches = keys.select { |key| index.signed?(key) }
        yield root,matches if block_given?
        signed.merge(matches)
      rescue RBS::ParsingError, SystemCallError
        failed += 1
      end
      p [packages.size,with_sig,files,failed,missing,signed.size]
      signed
    end

    def self.measure(data,scans,indices,projects,tables)
      hits = Set.new
      matched = Set.new
      nonself = Set.new
      PaidLimits.measure(data,nil) do |keys|
        data.each_with_index do |(g,ids,_,_,missing,_),i|
          model = Minimum.new(g)
          known = model.close(keys.filter_map { |app,k| k if app == i })
          names = indices[i].map(&:last).to_set
          ((ids - missing).to_set & model.forced - known).each do |id|
            scan = scans[i]
            scan.outer_calls(g.rows.fetch(id)).each do |call|
              next unless names.include?(call.name.to_s)
              hits << [i,id]
              kind,key = scan.hosts(tables[i],call)
              nonself << [i,id] if kind == :receiver
              yield i,id,call if block_given? && kind == :receiver
              matched << [i,id] if indices[i].include?(key)
            end
          end
        end
      end
      masks = CohortCurve.masks(hits,projects)
      [hits,nonself,matched].each { |set| p CohortCurve.counts(set,masks) }
    end

    def outer_calls(edges)
      edges.select(&:stop).filter_map { |e| @sites[e]&.last }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(5).to_a
  tables = []
  indices = inputs.map do |_,_,probe,dir,_|
    table = JSON.parse(File.read(File.join(probe,"out/table.json"))).fetch("modules")
    tables << table
    Chain::PackageReturns.inventory(table,dir)
  end
  runs,scans = inputs.map { |root,project,*| Chain::PackageReturns.collect_flow(root,project) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::PackageReturns.measure(data,scans,indices,inputs.map(&:last),tables)
end
