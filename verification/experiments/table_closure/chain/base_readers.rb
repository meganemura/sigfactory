# frozen_string_literal: true

require_relative "base_fields"
require_relative "field_lookup"

module Chain
  class BaseReaders < BaseFields
    def self.reads(text)
      parts = text.scan(/<%(?![%#])[-=]{0,2}(.*?)-?%>/m).flatten
      tree = Prism.parse(parts.join("\n"))
      return unless tree.success?
      ResponseRoute.nodes(tree.value).grep(Prism::InstanceVariableReadNode).map { |n| n.name.to_s }
    end

    def self.report(data,pairs,tables)
      counts = Hash.new(0)
      skipped = 0
      data.each_with_index do |row,i|
        root = pairs[i].first
        views = Set.new
        Dir.glob(File.join(root,"app/views/**/*.erb")).each do |path|
          next if File.symlink?(path)
          names = reads(File.read(path))
          names ? views.merge(names) : skipped += 1
        end
        scan = new
        scan.scan(Prism.parse(Input.read(root)).value)
        graph,ids,_,_,missing = row
        (Minimum.new(graph).close([]) & (ids - missing)).grep(/^v:/).each do |id|
          next unless scan.classify(id) == [false,:none]
          owner,name = id.delete_prefix("v:").split("@",2)
          status,key,info = FieldLookup.first(tables[i],[owner,false,name])
          if key
            path,line,_ = info
            code = path.delete_prefix("/runbox/app/")
            file = File.expand_path(code,root)
            status = :method
            if path.start_with?("/runbox/app/") && File.file?(file) && File.realpath(file).start_with?(File.realpath(root)+"/")
              tree = Prism.parse_file(file)
              if tree.success? && ResponseRoute.nodes(tree.value).grep(Prism::CallNode).any? { |n|
                n.location.start_line == line && %i[attr_reader attr_accessor].include?(n.name) &&
                  n.arguments&.arguments&.any? { |arg| Prism::SymbolNode === arg && arg.unescaped == name }
              }
                status = :reader
              end
            end
          end
          counts[[views.include?("@"+name),status]] += 1
        end
      end
      p counts,skipped
    end
  end
end

if $PROGRAM_NAME == __FILE__
  triples = ARGV.each_slice(3).to_a
  runs = triples.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  tables = triples.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::BaseReaders.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),triples,tables)
end
