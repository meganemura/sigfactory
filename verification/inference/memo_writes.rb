# frozen_string_literal: true

require_relative "memo_constructor"
require_relative "../../lib/sigfactory/workspace"

module MemoWrites
  extend self

  def scan(texts, receivers = nil, attributes = nil)
    names, any, own = Sigfactory::Workspace.variable_sets(texts)
    direct = Hash.new { |h, k| h[k] = [] }
    setters = Set.new
    candidates = []
    texts.each do |file, source|
      parsed = Prism.parse(source)
      raise ArgumentError unless parsed.success?
      receivers&.index(parsed.value)
      attributes&.index(parsed.value)
      MemoConstructor.nodes(parsed.value).each do |n|
        if n.is_a?(Prism::DefNode)
          write = MemoConstructor.shape(n)
          candidates << [file, write] if write && file.start_with?("app/")
        elsif n.type.to_s.start_with?("instance_variable_") && !n.is_a?(Prism::InstanceVariableReadNode)
          direct[n.name] << n
        elsif n.is_a?(Prism::CallNode) && %i[attr attr_writer attr_accessor].include?(n.name)
          (n.arguments&.arguments || []).each do |arg|
            if arg.is_a?(Prism::StringNode) || arg.is_a?(Prism::SymbolNode)
              setters << "@#{arg.unescaped}"
            elsif (names_for_arg = attributes&.expand(arg))
              setters.merge(names_for_arg)
            else
              any ||= :dynamic_attribute
            end
          end
        end
      end
    end
    candidates.map do |file, write|
      name = write.name.to_s
      reasons = []
      reasons << :dynamic if any
      reasons << :reflective if names.key?(name) || own.keys.any? { _1.last == name }
      reasons << :setter if setters.include?(name)
      resets = 0
      direct.fetch(write.name).each do |site|
        next if site.equal?(write)
        next if receivers&.separate?(write, site)
        if site.is_a?(Prism::InstanceVariableWriteNode) && site.value.is_a?(Prism::NilNode)
          resets += 1
        else
          reasons << :direct
        end
      end
      [file, write.location.start_line, name, resets, reasons.uniq]
    end
  end

  def check(rows)
    return if rows.empty?
    code = +"import MemoWrites\nopen MemoWrites\n"
    rows.each_with_index do |(_, _, _, resets, reasons), i|
      sites = [".cached"] + ([".reset"] * resets)
      sites << ".foreign" unless reasons.empty?
      list = "[#{sites.join(', ')}]"
      code << "def rule#{i} (m : Nat) := MemoWrites.exact m #{list} (by simp)\n"
      code << "example : closed #{list} = #{reasons.empty?} := by decide\n"
    end
    Constructor.verify(code, models: VerifiedChanges::MethodInputs::MODELS +
      ["NilGuard", VerifiedChanges::Truthiness::FLOW, "Truthiness", "MemoResult", "MemoConstructor", "MemoWrites"])
  end

  def check_output(texts, path, rbs, name, assignments)
    source = texts.fetch(path)
    klass = MemoResult.unique(Prism.parse(source).value.statements.body)
    method = MemoResult.unique(klass.body.body.grep(Prism::DefNode).select { _1.name == name })
    write = MemoConstructor.shape(method)
    return false unless write
    site = [path, write.location.start_line, write.name.to_s]
    row = MemoResult.unique(scan(texts).select { _1.take(3) == site })
    check([row])
    row.last.empty? && MemoConstructor.check(source, path, rbs, name, assignments)
  end

  def inventory(root)
    texts = Dir.glob("{app,lib}/**/*.rb", base: root).to_h { |p| [p, File.read(File.join(root, p))] }
    rows = scan(texts)
    check(rows)
    { app: File.basename(root), candidates: rows.size, reasons: rows.flat_map(&:last).tally,
      clean: rows.count { _1.last.empty? } }
  end
end

puts JSON.pretty_generate(ARGV.map { MemoWrites.inventory(_1) }) if $PROGRAM_NAME == __FILE__
