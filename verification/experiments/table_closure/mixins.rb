# frozen_string_literal: true

require "digest"
require_relative "renderer"

# Second conditional trial. Retain every earlier veto and every unreviewed
# ancestor. Normal method calls and callbacks still require a frame premise.
module Mixins
  FILES = {
    "Turbo::Streams::StreamName" => ["stream_name", "76abde12db96891bec86b97a41223bceafcbf950969feef2eded19dc2d0357c3"],
    "Turbo::Streams::Broadcasts" => ["broadcasts", "f7b92c583d253787ff5bf01e8a87268b2e18d00fb088c880659206d281318525"]
  }.freeze

  def self.verify(root)
    FILES.each do |name, (stem, hash)|
      file = File.join(root, "app/channels/turbo/streams", "#{stem}.rb")
      raise "Different source" unless Digest::SHA256.file(file).hexdigest == hash

      parsed = Prism.parse_file(file)
      raise "Invalid source" unless parsed.success?
      node = parsed.value.statements.body.first
      raise "Different module" unless node.is_a?(Prism::ModuleNode) && node.constant_path.slice == name
      queue = [node]
      until queue.empty?
        item = queue.pop
        raise "Field access" if item.class.name.include?("InstanceVariable")
        raise "Dynamic write" if item.is_a?(Prism::CallNode) && %i[instance_variable_set remove_instance_variable instance_eval class_eval].include?(item.name)
        queue.concat(item.compact_child_nodes)
      end
    end
  end

  def written_unseen(owner, name)
    original = super
    return original unless FILES.keys.any? { original == "#{_1}, a module of a library, may write it" }

    current = owner.delete_prefix("::")
    seen = Set.new
    until Sigfactory::ViewVariables::ROOTS.include?(current)
      return original unless seen.add?(current)
      info = @facts.namespace(current)
      return original unless info
      (info.includes + info.prepends).each do |value|
        mod = value.delete_prefix("::")
        next if FILES.key?(mod) || @code.modules.key?("::#{mod}") || @facts.namespace(mod)

        return original
      end
      current = info.superclass.to_s.delete_prefix("::")
    end
    nil
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Disposable mixin trial only" unless ENV["SIGFACTORY_ALLOW_BOOT"] == "1" &&
                                           ENV["RAILS_ENV"] == "test" && ARGV == ["rbs"]
  require "sigfactory"
  Mixins.verify(Gem.loaded_specs.fetch("turbo-rails").full_gem_path)
  Sigfactory::ViewVariables.singleton_class.prepend(Renderer::Experiment)
  Sigfactory::ViewVariables::Decision.prepend(Mixins)
  exit Sigfactory::CLI.new.run(ARGV)
end
