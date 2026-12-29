# frozen_string_literal: true

require "json"
require "digest"
require "prism"

# Check a source review against the locked tree, then group only the direct
# predicates that actually match its shape. A group is a review worklist.
module Predicates
  VERSIONS = {
    "platform_agent" => ["1.0.1", "a4daaca6608ff2e9786c198fe19e5779a0f1a236ac4adb745ee2bed2eafe283a"],
    "useragent" => ["0.16.11", "d358d713b4c8eeb7ebf6dc60f32843f70cf92439147ff0a4d865aee7937a7a8c"]
  }.freeze
  RUBY_SOURCES = {
    "string.c" => "42e9eb013607cf4e40941f85a6f93ee1530b9c0cf036c6483fb7e727807bd7df",
    "re.c" => "ce5621636396ccf1e86835d953a9627f838fbb5fd608e7612af79c9d7b06b4b2"
  }.freeze
  module_function

  def verify(root, gems, ruby)
    lock = File.readlines(File.join(root, "Gemfile.lock"), chomp: true)
    VERSIONS.each do |name, (version, digest)|
      raise "Different lock" unless lock.include?("    #{name} (#{version})")
      dir = File.join(gems, "#{name}-#{version}")
      sources = Dir.glob("lib/**/*.rb", base: dir).sort.map do |file|
        file + "\0" + Digest::SHA256.file(File.join(dir, file)).hexdigest
      end
      raise "Review changed gem" unless Digest::SHA256.hexdigest(sources.join("\n")) == digest
    end
    RUBY_SOURCES.each do |file, digest|
      raise "Review changed Ruby" unless Digest::SHA256.file(File.join(ruby, file)).hexdigest == digest
    end
  end

  def direct(node, name)
    node.is_a?(Prism::CallNode) && !node.safe_navigation? && !node.block && node.name == name
  end

  def match?(node)
    return false unless direct(node, :match?)
    args = node.arguments&.arguments
    return false unless args&.one? && args.first.is_a?(Prism::RegularExpressionNode)

    browser = node.receiver
    return false unless direct(browser, :browser) && !browser.arguments
    parser = browser.receiver
    direct(parser, :user_agent) && !parser.receiver && !parser.arguments
  end

  def locate(parsed, line)
    return unless parsed.success? && !parsed.data_loc
    classes = parsed.value.statements.body.grep(Prism::ClassNode)
    return unless classes.one? && classes.first.superclass&.slice == "PlatformAgent"
    klass = classes.first
    return unless klass.body.is_a?(Prism::StatementsNode)

    methods = klass.body.body.grep(Prism::DefNode).select do |method|
      next unless !method.receiver && method.body.is_a?(Prism::StatementsNode)
      nodes = method.body.body
      nodes.one? && nodes.first.location.start_line == line && match?(nodes.first)
    end
    [klass.constant_path.slice, methods.first.name] if methods.one?
  end
end

if $PROGRAM_NAME == __FILE__
  root, gems, ruby, report = ARGV
  Predicates.verify(root, gems, ruby)
  leaks = File.readlines(report).map { JSON.parse(_1) }
  groups = leaks.filter_map do |row|
    next unless row["kind"] == "result" && row["type"] == "bool"
    path, line = row.fetch("at").split(":")
    next unless path.match?(%r{\Aapp/[\w/]+\.rb\z})
    pair = Predicates.locate(Prism.parse_file(File.join(root, path)), Integer(line))
    next unless pair && row["subject"] == "the result of #{pair.join('#')}"

    [pair.first, row["what"]]
  end
  puts "#{groups.size}/#{leaks.size} matched across #{groups.uniq.size} shared receiver obligations"
end
