# frozen_string_literal: true

require "steep"
require "prism"
require "digest"

# Keep only selectors whose text literally spells an identifier.
def key(name, line, column, text)
  return unless text == name.to_s && text.match?(/\A[a-zA-Z_]\w*[!?]?\z/)

  [line, column, text]
end

def prism_calls(root)
  results = []
  nodes = [root]
  nodes.each do |node|
    nodes.concat(node.compact_child_nodes)
    next unless node.is_a?(Prism::CallNode) && (loc = node.message_loc)
    next unless (site = key(node.name, loc.start_line, loc.start_character_column, loc.slice))

    results << [site, node.location.start_line, node.location.start_character_column, loc.start_column]
  end
  results
end

def translated_calls(root)
  nodes = [root].compact
  nodes.filter_map do |node|
    nodes.concat(node.children.grep(Parser::AST::Node))
    next unless %i[send csend].include?(node.type) && (loc = node.loc.selector)

    key(node.children[1], loc.line, loc.column, loc.source)
  end
end

def compare(source, counts)
  parsed = Prism.parse(source)
  return counts[:prism_errors] += 1 unless parsed.success?

  buffer = Parser::Source::Buffer.new("sample.rb", 1, source: source)
  tree = Steep::Source.new_parser.parse_with_comments(buffer).first
  sites = prism_calls(parsed.value)
  other = translated_calls(tree)
  keys = sites.map(&:first)
  counts[:compared] += 1
  counts[:prism] += keys.size
  counts[:translated] += other.size
  counts[:different_files] += 1 unless keys.tally == other.tally
  counts[:only_prism] += (keys - other).size
  counts[:only_translated] += (other - keys).size
  counts[:translated_duplicates] += other.size - other.uniq.size
  if ENV["SHOW_DIFF"] && keys.tally != other.tally
    warn [(keys - other).first(2), (other - keys).first(2)].inspect
  end
  counts[:shared_line] += sites.size - sites.map { |k, line,| [line, k.last] }.uniq.size
  counts[:shared_start] += sites.size - sites.map { |k, line, col,| [line, col, k.last] }.uniq.size
  counts[:shared_selector] += keys.size - keys.uniq.size
  counts[:byte_difference] += sites.count { |k, _, _, byte| k[1] != byte }
rescue Parser::SyntaxError
  counts[:translation_errors] += 1
end

if $PROGRAM_NAME == __FILE__
  abort "usage: ruby count.rb GEMS_DIRECTORY" unless ARGV.one? && File.directory?(ARGV.first)
  counts = Hash.new(0)
  digest = Digest::SHA256.new
  Dir.glob("*/lib/**/*.rb", base: ARGV.first).each do |path|
    bytes = File.binread(File.join(ARGV.first, path))
    digest.update(path).update(0.chr).update(Digest::SHA256.digest(bytes))
    source = bytes.force_encoding("UTF-8")
    if source.valid_encoding?
      compare(source, counts)
    else
      counts[:invalid_utf8] += 1
    end
  end
  puts digest.hexdigest
  p counts.sort.to_h
end
