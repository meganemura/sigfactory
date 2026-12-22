# frozen_string_literal: true

# What the conditions the forms ask for would cost: each file of the gems
# installed on this machine in which one of them names a place and the rule
# as it stands names none. A prompt's gems are left out, as the rule does.
#
#   ruby verification/binding_uses/cost.rb CHECKOUT GEMS_FOLDER...

checkout, *folders = ARGV
$LOAD_PATH.unshift(File.join(File.expand_path(checkout), "lib"))
require "sigfactory/binding_uses"
USES = Sigfactory::BindingUses
NAMED = %i[send public_send __send__ try try! method public_method instance_method public_instance_method singleton_method alias_method delegate def_delegator def_delegators then map].freeze
STRINGS = %i[class_eval module_eval class_exec module_exec instance_exec].freeze

def named?(node) = (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && node.unescaped.b == "binding"

# The conditions, each with its test of one node.
ASKED = {
  "the name binding given to a block, a send, a method object, or an alias" => lambda { |node|
    (node.is_a?(Prism::BlockArgumentNode) && named?(node.expression)) ||
      (node.is_a?(Prism::AliasMethodNode) && named?(node.old_name)) ||
      # The first name of a delegation is its target.
      (node.is_a?(Prism::CallNode) && NAMED.include?(node.name) && (node.name.start_with?("def_") ? node.arguments&.arguments&.drop(1) : node.arguments&.arguments)&.any? { named?(_1) })
  },
  "add_trace_func" => ->(node) { node.is_a?(Prism::CallNode) && node.name == :add_trace_func },
  "a string for a block's own instance_eval" => lambda { |node|
    node.is_a?(Prism::CallNode) && node.name == :instance_eval && node.receiver && node.arguments&.slice&.b&.match?(/\bbinding\b/)
  },
  "a refinement of Proc or Binding" => ->(node) { node.is_a?(Prism::CallNode) && node.name == :refine && %w[Proc Binding].include?(node.arguments&.slice) },
  "a subclass of Proc" => ->(node) { node.is_a?(Prism::ClassNode) && node.superclass&.slice&.delete_prefix("::") == "Proc" },
  "code for a frame that evals in it with class_eval" => lambda { |node|
    node.is_a?(Prism::CallNode) && node.name == :eval && "#{node.receiver&.slice} #{node.arguments&.arguments&.at(1)&.slice}".match?(/[.\w]\.binding\b/) &&
      node.arguments&.arguments&.first.is_a?(Prism::StringNode) && STRINGS.any? { |name| node.arguments.arguments.first.unescaped.b.include?(name.name) }
  }
}.freeze

gems = {}
folders.each { |folder| Dir["#{folder}/*"].each { |path| gems[File.basename(path)] ||= path if File.directory?(path) } }
seen = {}
read = 0
gems.sort.each do |name, path|
  next if USES::PROMPTS.include?(name.sub(/-\d.*/, "")) || name == "debug"

  Dir["#{path}/{lib,app}/**/*.rb"].each do |file|
    text = File.read(file, encoding: "UTF-8")
    next if seen[text.hash]

    seen[text.hash] = true
    next unless text.b.match?(/\bbinding\b|trace_func|\bProc\b/n)

    result = Prism.parse(text)
    next unless result.success?

    read += 1
    next if USES.writer(text, asserts: file.end_with?("active_support/testing/assertions.rb"))

    result.value.breadth_first_search do |node|
      ASKED.each { |why, test| puts "#{name} #{file.delete_prefix("#{path}/")}:#{node.location.start_line} #{why}" if test.call(node) }
      false
    end
  end
end
puts "#{gems.size} gems, #{seen.size} files, #{read} parsed"
