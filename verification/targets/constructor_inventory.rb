# frozen_string_literal: true

require "digest"
require "prism"
require_relative "constructor_path"

module ConstructorInventory
  # Paths and file contents in the two checked roots of b1041cb.
  PIN = "d361d7e854f54351f7584187d1ddf29d8ec4232b0720c02be9a7a5d6ec09bbae"
  module_function

  def shape(node)
    args = (node.arguments&.arguments || []).dup
    keywords = args.pop if args.last.is_a?(Prism::KeywordHashNode)
    if args.any? { |a| a.is_a?(Prism::SplatNode) || a.is_a?(Prism::ForwardingArgumentsNode) }
      raise "unknown positional arguments"
    end
    keys = (keywords&.elements || []).map do |pair|
      unless pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode)
        raise "unknown keywords"
      end
      pair.key.unescaped
    end
    raise "duplicate keywords" unless keys == keys.uniq

    [args.size, keys]
  end

  def scan(path, text, audit = nil)
    parsed = Prism.parse(text)
    raise "cannot parse #{path}" unless parsed.success?

    audit&.inspect_file(path, text, parsed.value)
    pending = [parsed.value]
    rows = []
    while (node = pending.pop)
      pending.concat(node.compact_child_nodes.reverse)
      next unless node.is_a?(Prism::CallNode) && node.name == :new

      rows << [path, node.location.start_line, *shape(node)]
    end
    rows
  end

  def read(root)
    files = Dir.glob("{app,lib}/**/*.rb", File::FNM_DOTMATCH, base: root).sort
    audit = ConstructorPath.new
    digest = Digest::SHA256.new
    sites = files.flat_map do |path|
      text = File.binread(File.join(root, path))
      digest << path << "\0" << Digest::SHA256.hexdigest(text)
      scan(path, text, audit)
    end
    raise "CodeTriage source differs from b1041cb" unless digest.hexdigest == PIN

    [sites, audit.events]
  end
end
