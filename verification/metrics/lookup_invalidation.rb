# frozen_string_literal: true

require "prism"

# Negative evidence only. A clean scan cannot establish lookup.
module LookupInvalidation
  module_function

  def reason(node, selectors)
    case node
    when Prism::DefNode
      :definition if selectors.include?(node.name)
    when Prism::AliasMethodNode, Prism::UndefNode
      :alias_or_undef
    when Prism::CallNode
      case node.name
      when :using, :refine then :lexical
      when :include, :prepend, :extend then :ancestors
      when :class_eval, :module_eval, :instance_eval, :eval then :evaluation
      when :send, :__send__, :public_send
        target = node.arguments&.arguments&.first
        return :computed unless target.is_a?(Prism::SymbolNode) || target.is_a?(Prism::StringNode)

        :reflective if %w[send __send__ public_send define_method define_singleton_method
                          alias_method remove_method undef_method prepend include extend
                          using refine class_eval module_eval instance_eval eval].include?(target.unescaped)
      when :define_method, :define_singleton_method, :alias_method, :remove_method, :undef_method
        :mutation
      end
    end
  end

  def reasons(source, selectors)
    result = Prism.parse(source)
    return [:parse] unless result.success?

    found = []
    result.value.breadth_first_search do |node|
      hit = reason(node, selectors)
      found << hit if hit
      false
    end
    found.uniq
  end

  # The caller pins an ordered, complete source closure and a trusted
  # external dispatch revision. Keep exact bytes even for clean files.
  def key(files, selectors, revision)
    return unless revision.is_a?(String) && !revision.empty? && files.is_a?(Hash) && !files.empty?
    return unless selectors.is_a?(Array) && !selectors.empty? && selectors.all?(Symbol)

    entries = files.map do |path, source|
      return unless path.is_a?(String) && !path.empty? && source.is_a?(String)
      return unless reasons(source, selectors).empty?

      [path.dup.freeze, source.encoding.name, source.b.freeze].freeze
    end
    [entries.freeze, selectors.dup.freeze, revision.dup.freeze].freeze
  end

  def reuse?(old, current)
    !old.nil? && old == current
  end

  def inventory(root, selectors)
    files = Dir.glob(File.join(root, "{app,lib}", "**", "*.rb"))
    raise "empty inventory" if files.empty?

    rows = files.map { |path| reasons(File.binread(path), selectors) }
    [File.basename(root), files.size, rows.count(&:empty?), rows.flatten.tally]
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each do |root|
    [%i[compact_blank reject join], %i[image_tag tag]].each do |selectors|
      p [selectors, LookupInvalidation.inventory(root, selectors)]
    end
  end
end
