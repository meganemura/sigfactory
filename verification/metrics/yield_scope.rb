# frozen_string_literal: true

# Static denominator for yield research. Never execute target source
# or export identifiers. A reader match is not a verified method.
require "json"
require "open3"
require_relative "../lean/yield_relay"

module YieldScope
  def self.walk(node, &block)
    return if node.is_a?(Prism::DefNode) || node.is_a?(Prism::ClassNode) ||
              node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::SingletonClassNode)
    yield node if node.is_a?(Prism::YieldNode)
    node.compact_child_nodes.each { walk(_1, &block) }
  end

  def self.reason(method)
    sites = []
    method.compact_child_nodes.each { walk(_1) { |site| sites << site } }
    return if sites.empty?
    return :singleton if method.receiver
    text = method.location.slice
    return :direct_candidate if YieldGuard.extract(text)
    return :relay_candidate if YieldRelay.extract(text)
    return :multiple_sites if sites.size > 1
    args = sites.first.arguments&.arguments || []
    return :no_value if args.empty?
    return :multiple_arguments if args.size > 1
    return :expansion_or_keywords if args.first.is_a?(Prism::SplatNode) || args.first.is_a?(Prism::KeywordHashNode)
    return :other_expression unless args.first.is_a?(Prism::LocalVariableReadNode)
    return :other_parameters unless YieldSource.single(method.parameters)
    :other_control_or_binding
  end

  def self.count(text, classifier: self)
    parsed = Prism.parse(text)
    return unless parsed.success?
    stack = [parsed.value]
    reasons = []
    until stack.empty?
      node = stack.pop
      stack.concat(node.compact_child_nodes)
      reasons << classifier.reason(node) if node.is_a?(Prism::DefNode)
    end
    reasons.compact.tally
  end

  def self.measure(dir, classifier: self, unit: :yield_definitions)
    revision, status = Open3.capture2("git", "-C", dir, "rev-parse", "HEAD")
    raise "missing revision" unless status.success?
    files, tracked = Open3.capture2("git", "-C", dir, "ls-files", "-z", "--", "app", "lib")
    raise "missing tracked file list" unless tracked.success?
    paths = files.split("\0").select { _1.end_with?(".rb") }
    raise "modified target" unless system("git", "-C", dir, "diff", "--quiet", "HEAD", "--", "app", "lib")
    return {status: "unavailable"} if paths.empty?
    counts = Hash.new(0)
    failures = 0
    paths.each do |path|
      result = count(File.binread(File.join(dir, path)), classifier: classifier)
      if result
        result.each { |key, n| counts[key] += n }
      else
        failures += 1
      end
    end
    {revision: revision.strip, files: paths.size, parse_failures: failures,
     unit => counts.values.sum, reasons: counts.sort.to_h}
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: yield_scope.rb ROOT..." if ARGV.empty?
  ARGV.each { |root| puts JSON.generate(YieldScope.measure(root)) }
end
