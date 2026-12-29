# frozen_string_literal: true

require_relative "multiple_results"

module Chain
  class MultipleMacros < MultipleResults
    def self.classify(tree,line)
      calls = ResponseRoute.nodes(tree).grep(Prism::CallNode).select { |n| n.location.start_line == line }
      names = calls.map(&:name)
      return :batch if names.include?(:batch)
      return :delegate if names.include?(:delegate)
      return :reader if (names & %i[attr_reader attr_accessor mattr_accessor cattr_accessor class_attribute]).any?
      return :dynamic if (names & %i[define_method define_singleton_method class_eval module_eval]).any?
      return :scope if names.include?(:scope)
      names.empty? ? :no_call : :other
    end

    def self.audit(pairs,projects,tables,dirs,gems)
      groups = Hash.new { |h,k| h[k] = Set.new }
      cache = {}
      report(pairs,projects,tables,dirs,gems) do |i,id,entries|
        flags = entries.map do |path,line,_|
          cache[[i,path,line]] ||= begin
            root = path.start_with?("/runbox/gems/") ? gems[i] : File.join(dirs[i],"app")
            file = File.join(root,path.split("/",4).last)
            raise "invalid file" unless File.realpath(file).start_with?(File.realpath(root)+"/")
            classify(Prism.parse_file(file).value,line)
          end
        end
        groups[flags.uniq.sort] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] }
      p cache.values.tally
    end
  end
end
if $PROGRAM_NAME == __FILE__
  quads = ARGV.each_slice(4).to_a
  tables = quads.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::MultipleMacros.audit(quads.map { _1.take(2) },quads.map { _1[1] },tables,quads.map { _1[2] },quads.map(&:last))
end
