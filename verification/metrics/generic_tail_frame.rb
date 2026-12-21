# frozen_string_literal: true

require "prism"
require File.expand_path(ARGV.shift)

def audit(src)
  rewrite = Sigfactory::GenericTails.rewrite(src)
  return [] if rewrite.defs.empty?
  trees = [src, rewrite.text].map do |code|
    result = Prism.parse(code)
    raise "parse failure" unless result.success?
    defs = []
    result.value.breadth_first_search do |node|
      defs << node if node.is_a?(Prism::DefNode) && rewrite.defs.include?(node.location.start_line)
      false
    end
    defs
  end
  raise "ambiguous correspondence" unless trees.all? { |ds| ds.size == rewrite.defs.size }
  trees.first.zip(trees.last).map do |a, b|
    before = a.body.body
    after = b.body.body
    write, read = after.last(2)
    next :wrapper unless write.is_a?(Prism::LocalVariableWriteNode) && read.is_a?(Prism::LocalVariableReadNode) &&
                         write.name == read.name && read.depth.zero? && write.depth.zero? &&
                         b.locals == a.locals + [read.name]
    next :prefix unless before[0...-1].size == after.size - 2 &&
                        before[0...-1].zip(after[0...-2]).all? { |x, y| x === y }
    before.last.copy(flags: before.last.send(:flags) & ~Prism::NodeFlags::NEWLINE) === write.value ? :same : :rhs
  end
end

def evaluate(src)
  [src, Sigfactory::GenericTails.rewrite(src).text].map do |text|
    obj = Object.new
    obj.singleton_class.class_eval(text)
    obj.get
  end
end

frame = "def inspect_block(&b) = b.binding.local_variables\ndef get\n  inspect_block { 1 }\nend"
raise unless audit(frame) == [:same] && evaluate(frame) == [[], [:v]]
["take(v:)", "v!=1"].each do |expr|
  src = "def take(v:) = v\ndef v = 1\ndef get\n  [1].map { #{expr} }\nend"
  raise unless audit(src) == [:same] && evaluate(src).uniq.size == 1
end
ARGV.each do |root|
  files = Dir[File.join(root, "{app,lib}/**/*.rb")]
  abort "missing files" if files.empty?
  p [File.basename(root), files.size, files.flat_map { |file| audit(File.read(file)) }.tally]
end
