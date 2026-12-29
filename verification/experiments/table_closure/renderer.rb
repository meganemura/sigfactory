# frozen_string_literal: true

# Measure one conditional change to view analysis in a disposable process.
# Do not load this experiment in a normal application or install its output.
require "prism"

module Renderer
  module_function

  def keywords(node)
    return unless node.is_a?(Prism::KeywordHashNode)

    pairs = {}
    node.elements.each do |pair|
      return unless pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode)
      key = pair.key.unescaped
      return if pairs.key?(key)

      pairs[key] = pair.value
    end
    pairs
  end

  def plain(node, name)
    node.is_a?(Prism::CallNode) && node.name == name && !node.block && !node.safe_navigation?
  end

  def named_partial?(node)
    return false unless plain(node, :render) && !node.receiver
    options = node.arguments&.arguments
    return false unless options&.one?
    keys = keywords(options.first)
    return false unless keys && (keys.keys - %w[turbo_stream status]).empty?
    return false if keys["status"] && !keys["status"].is_a?(Prism::SymbolNode)

    replace = keys["turbo_stream"]
    return false unless plain(replace, :replace) && plain(replace.receiver, :turbo_stream)
    return false if replace.receiver.receiver || replace.receiver.arguments
    args = replace.arguments&.arguments
    return false unless args&.size == 2 && args.first.is_a?(Prism::StringNode)
    rendering = keywords(args.last)
    return false unless rendering && (rendering.keys - %w[partial locals]).empty?

    rendering["partial"].is_a?(Prism::StringNode) &&
      rendering["partial"].unescaped.match?(%r{\A\w+(?:/\w+)+\z})
  end

  module Experiment
    def target(call)
      original = super
      return original unless original.kind == :unknown && Renderer.named_partial?(call)

      Sigfactory::ViewVariables::Target.new(kind: :other, name: nil)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Disposable renderer trial only" unless ENV["SIGFACTORY_ALLOW_BOOT"] == "1" &&
                                               ENV["RAILS_ENV"] == "test" && ARGV == ["rbs"]
  require "sigfactory"
  Sigfactory::ViewVariables.singleton_class.prepend(Renderer::Experiment)
  exit Sigfactory::CLI.new.run(ARGV)
end
