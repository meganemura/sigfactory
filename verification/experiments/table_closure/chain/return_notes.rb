# frozen_string_literal: true

require_relative "singleton_unions"
require_relative "pinned_dispatch"

module Chain
  class ReturnNotes
    attr_reader :names,:failed

    def initialize
      @names = Hash.new { |h,k| h[k] = Set.new }
      @failed = 0
    end

    def read(text,source)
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
          names[node.name.to_s] << source if comment.match?(/\A#\s*@return\s+\[[^\]]+\]|\A#:\s*.*->\s*\S/)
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
          read(File.binread(file),source)
        rescue SystemCallError, ArgumentError, EncodingError
          @failed += 1
        end
      end
      self
    end

    def self.report(data,runs,scans,pairs)
      indexes = pairs.map { |pair| new.index(*pair) }
      counts = Hash.new(0)
      SingletonUnions.measure(data,runs,scans,pairs) do |i,_,names|
        hits = names.map { |name| indexes[i].names[name] }
        counts[hits.all?(&:empty?) ? :none : hits.any?(&:empty?) ? :partial : hits.reduce(:|).to_a.sort] += 1
      end
      p counts,indexes.map(&:failed)
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs,scans = pairs.map { Chain::SingletonSends.collect_flow(*_1) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::ReturnNotes.report(data,runs,scans,pairs)
end
