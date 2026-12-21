# frozen_string_literal: true

require_relative "../../lib/sigfactory"
require "open3"
require "json"

# Last constant names give syntax candidates, never identity evidence.
module PrependSelectors
  def self.read(texts)
    modules = Hash.new { |h,k| h[k] = [] }
    sites = Hash.new { |h,k| h[k] = [] }
    texts.each do |path, source|
      parsed = Prism.parse(source)
      raise "parse failed" unless parsed.success?
      stack = [[parsed.value, nil]]
      until stack.empty?
        node, hook = stack.pop
        modules[node.name] << node if node.is_a?(Prism::ModuleNode)
        if node.is_a?(Prism::CallNode) && node.name == :prepend
          sites[[path, node.location.start_offset]] << [node, hook]
        end
        node.compact_child_nodes.each do |child|
          outer = if node.is_a?(Prism::CallNode) && node.block.equal?(child)
            node.name == :on_load ? node : nil
          else
            hook
          end
          stack << [child, outer]
        end
      end
    end
    defs = Sigfactory::Redefined.definitions(texts)
    defs.filter_map do |d|
      next if d.owners || d.names
      rows = sites[[d.path, d.offset]]
      next :other unless rows.one?
      node, hook = rows.first
      next :unsupported unless hook && hook.arguments&.arguments&.size == 1 &&
        node.arguments&.arguments&.size == 1 && !node.block
      arg = node.arguments.arguments.first
      next :ambiguous unless arg.is_a?(Prism::ConstantReadNode) && modules[arg.name].one?
      body = modules[arg.name].first.body
      next :unsupported unless body.is_a?(Prism::StatementsNode)
      simple = body.body.all? do |s|
        case s
        when Prism::DefNode then !s.receiver
        when Prism::ConstantWriteNode then true # RHS effects still unknown
        when Prism::CallNode then !s.receiver && !s.arguments && !s.block && s.name == :private
        else false
        end
      end
      next :unsupported unless simple
      size = body.body.grep(Prism::DefNode).map(&:name).uniq.size
      kind = case hook.receiver&.location&.slice
      when "Rails.autoloaders.once" then :once
      when "ActiveSupport" then :active_support
      else :other_hook
      end
      "#{kind}/#{size}"
    end.tally
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each do |root|
    git = lambda do |*args|
      output, status = Open3.capture2("git", "-C", root, *args)
      raise unless status.success?
      output
    end
    revision = git.call("rev-parse", "HEAD").strip
    files = git.call("ls-files", "-z", "--", "app", "lib").split("\0").grep(/\.rb\z/)
    raise if files.empty?
    git.call("diff", "--quiet", "HEAD", "--", "app", "lib")
    texts = files.to_h { |p| [p, File.read(File.join(root, p))] }
    puts JSON.generate(revision:, files: files.size, candidates: PrependSelectors.read(texts))
  end
end
