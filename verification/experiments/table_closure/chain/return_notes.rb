# frozen_string_literal: true

require_relative "singleton_unions"
require_relative "pinned_dispatch"

module Chain
  class ReturnNotes
    attr_reader :names,:failed,:locations

    def initialize
      @names = Hash.new { |h,k| h[k] = Set.new }
      @locations = Hash.new { |h,k| h[k] = Set.new }
      @hints = Hash.new { |h,k| h[k] = Set.new }
      @failed = 0
    end

    def self.scalar(comment)
      type = comment[/\A#\s*@return\s+\[([^\]]+)\]/,1] || comment[/\A#:\s*.*->\s*(\S+)\s*\z/,1]
      name = type&.strip&.delete_prefix("::")
      return "bool" if name == "Boolean"
      CoreHypotheses::SCALARS.include?(name) ? name : :unknown
    end

    def read(text,source,path = nil)
      return unless text.include?("@return") || text.include?("#:")
      tree = Prism.parse(text)
      unless tree.success?
        @failed += 1
        return
      end
      comments = tree.comments.to_h { |c| [c.location.start_line,c.location.slice] }
      ResponseRoute.nodes(tree.value).grep(Prism::DefNode).each do |node|
        line = node.location.start_line - 1
        while (comment = comments[line])
          if comment.match?(/\A#\s*@return\s+\[[^\]]+\]|\A#:\s*.*->\s*\S/)
            names[node.name.to_s] << source
            @hints[[node.name.to_s,path,node.location.start_line]] << ReturnNotes.scalar(comment) if path
            locations[node.name.to_s] << [path,node.location.start_line] if path
          end
          line -= 1
        end
      end
    end

    def index(root,project)
      lock = File.read(File.join(root,"Gemfile.lock"))
      gems = File.realpath(File.join(project,"../gems"))
      [[:app,File.realpath(root),"{app,lib}/**/*.rb"],[:gem,gems,"ruby/*/{gems,bundler/gems}/*/lib/**/*.rb"]].each do |source,base,pattern|
        versions = {}
        Dir.glob(pattern,base:base).each do |path|
          if source == :gem
            prefix = path.partition("/lib/").first
            versions[prefix] = PinnedDispatch.pinned?(prefix + "/lib/",lock) unless versions.key?(prefix)
            next unless versions[prefix]
          end
          file = File.realpath(File.join(base,path))
          next unless file.start_with?(base + "/")
          read(File.binread(file),source,"/runbox/#{source == :gem ? :gems : :app}/#{path}")
        rescue SystemCallError, ArgumentError, EncodingError
          @failed += 1
        end
      end
      self
    end

    def eager(modules)
      @loaded = Hash.new { |h,k| h[k] = Set.new }
      @entries = Hash.new { |h,k| h[k] = [] }
      modules.each_value do |mod|
        %w[own methods].each do |side|
          mod.fetch(side).each do |name,info|
            next unless locations.key?(name)
            path,line,original = info
            hit = original == name && locations[name].include?([path,line])
            @entries[name] << hit
            @loaded[name].merge(@hints.fetch([name,path,line])) if hit
          end
        end
      end
    end

    def hypothesis(keys)
      tags = keys.map { |key| @loaded[key] }
      return :incomplete if tags.any?(&:empty?)
      combined = tags.reduce(:|)
      return :unsupported if combined.include?(:unknown)
      combined.one? ? :single : :union
    end

    def coverage(keys)
      lists = keys.map { |name| @entries[name] }
      return :missing if lists.any?(&:empty?)
      return :unmatched unless lists.all?(&:any?)
      lists.all?(&:all?) ? :all : :some
    end

    def self.report(data,runs,scans,pairs)
      indexes = pairs.map { |pair| new.index(*pair) }
      dirs = ENV["EAGER_DIRS"]&.split(File::PATH_SEPARATOR)
      indexes.each_with_index do |index,i|
        index.eager(JSON.parse(File.read(File.join(dirs.fetch(i),"out/table.json"))).fetch("modules")) if dirs
      end
      coverage = Hash.new(0)
      counts = Hash.new(0)
      SingletonUnions.measure(data,runs,scans,pairs) do |i,_,names|
        hits = names.map { |name| indexes[i].names[name] }
        coverage[[indexes[i].coverage(names),indexes[i].hypothesis(names)]] += 1 if dirs && hits.none?(&:empty?)
        counts[hits.all?(&:empty?) ? :none : hits.any?(&:empty?) ? :partial : hits.reduce(:|).to_a.sort] += 1
      end
      p counts,indexes.map(&:failed),coverage
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs,scans = pairs.map { Chain::SingletonSends.collect_flow(*_1) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::ReturnNotes.report(data,runs,scans,pairs)
end
