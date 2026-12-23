# frozen_string_literal: true
# rbs_inline: enabled

require "ripper"
require "set"

module Sigfactory
  # The names a render of the app may hand a partial as a local. Action View
  # writes the locals of a render ahead of every method of the view, so in a
  # partial with no strict locals `session` is the order that
  # `render "session", session: order` passes, though the view answers
  # `session` too. Reflect asks it before it reads a bare name as a call.
  #
  # It asks by the name and follows no hash: a name that the app's code or
  # its templates write as a key, a symbol, or a string may be handed on
  # through any number of `**options`. Such a local is untyped, so a name
  # too many loses a check and says nothing false. A hash that a gem makes
  # is not seen. The tests are left out: what a view test passes no page
  # passes. Reflect loads it in the app, so it needs nothing but Ripper.
  class HandedLocals
    # Folders at the top that hold no code that renders a page.
    ASIDE = %w[test spec features db vendor node_modules tmp log public storage coverage].freeze #: Array[String]

    # The options that hand a partial a local with the partial's own name.
    OWN = %w[object collection].freeze #: Array[String]

    # The options that name the partials those reach.
    NAMING = %w[partial layout].freeze #: Array[String]

    # @rbs @names: Set[String]
    # @rbs @own: Set[String]
    # @rbs @any: bool

    # @rbs root: String
    # @rbs templates: Array[untyped]
    #: (String, Array[untyped]) -> HandedLocals
    def self.read(root, templates)
      folders = Dir.children(root).reject { ASIDE.include?(_1) || _1.start_with?(".") }.sort
      files = folders.flat_map { |folder| Dir.glob("#{folder}/**/*.rb", base: root) }
      trees = files.filter_map do |path|
        Ripper.sexp(File.read(File.join(root, path), encoding: "UTF-8"))
      rescue StandardError
        nil
      end
      new(templates + trees)
    end

    # @rbs trees: Array[untyped]
    #: (Array[untyped]) -> void
    def initialize(trees)
      @names = Set.new
      @own = Set.new
      @any = false
      trees.each { walk(_1, false) }
    end

    # Whether a render may hand the partial of the name in the folder a
    # local of the name given. A partial's own name is a local where a
    # render passes an object or a collection, and where it renders a
    # record, whose partial is `orders/_order` unless its class says
    # otherwise. `render "flash"` hands on no `flash`.
    # @rbs partial: String
    # @rbs folder: String
    # @rbs name: String
    #: (String, String, String) -> bool
    def to?(partial, folder, name)
      return true if @names.include?(name)
      return false unless partial == name

      @any || @own.include?(name) || File.basename(folder) == ActiveSupport::Inflector.pluralize(name)
    end

    private

    # declaring: whether the node is in the body of a class, where
    # `helper_method :current_user` hands a name to the class and to no
    # render.
    # @rbs node: untyped
    # @rbs declaring: bool
    #: (untyped, bool) -> void
    def walk(node, declaring)
      return unless node.is_a?(Array)

      case node[0]
      when :class, :module, :sclass then return node.each { walk(_1, true) }
      when :def, :defs then @any ||= node.flatten.include?("to_partial_path")
        return node.each { walk(_1, false) }
      when :method_add_block
        return walk_block(node, declaring)
      when :command
        return walk_arguments(node[2]) if declaring
        return walk_render(node[2]) if Reflect.render_name?(node[1])
      when :method_add_arg
        called = node[1].is_a?(Array) && node[1][0] == :fcall
        return walk_arguments(node[2]) if declaring && called
        return walk_render(node[2]) if called && Reflect.render_name?(node[1][1])
      when :bare_assoc_hash, :hash
        own_name(node)
      when :assoc_new
        # The name of a partial is no name of a local.
        return walk(node[1], false) if NAMING.include?(Reflect.option_name(node[1]).to_s) && Reflect.string_literal(node[2])
      when :@label then @names << node[1].delete_suffix(":")
      when :symbol, :array then spelled(node[1])
      when :string_content then spelled(node[1]) if node.size == 2
      end
      node.each { walk(_1, declaring) }
    end

    # A concern's `included do` declares as the body of a class does, and
    # any other block runs code.
    # @rbs node: untyped
    # @rbs declaring: bool
    #: (untyped, bool) -> void
    def walk_block(node, declaring)
      called = node[1]
      walk(called, declaring)
      walk(node[2], declaring && called.is_a?(Array) && called.flatten.include?("included"))
    end

    # The arguments of a declaration: what a hash or a call among them
    # holds, without the names it lists.
    # @rbs node: untyped
    #: (untyped) -> void
    def walk_arguments(node)
      return unless node.is_a?(Array)
      return if %i[symbol_literal string_literal array].include?(node[0])
      return walk(node, false) if node[0].is_a?(Symbol) && !%i[args_add_block args_add_star arg_paren].include?(node[0])

      node.each { walk_arguments(_1) }
    end

    # The arguments of a render. The first, when it is a string, names a
    # partial or a template.
    # @rbs node: untyped
    #: (untyped) -> void
    def walk_render(node)
      list = node
      list = list[1] while list.is_a?(Array) && %i[arg_paren args_add_block].include?(list[0])
      return walk(list, false) unless list.is_a?(Array) && list[0].is_a?(Array)

      list.each_with_index { |item, index| walk(item, false) unless index.zero? && Reflect.string_literal(item) }
    end

    # The names a symbol, a string, or a list such as `%i[session flash]`
    # spells.
    # @rbs node: untyped
    #: (untyped) -> void
    def spelled(node)
      return unless node.is_a?(Array)
      return node.each { |part| spelled(part) if part.is_a?(Array) && part[0].is_a?(Symbol) && part[0].start_with?("@") } unless node[0].is_a?(Symbol)

      @names << node[1] if node[0].start_with?("@") && node[1].is_a?(String)
    end

    # The partials a hash with `object:` or `collection:` names, or any
    # partial where it names one the text does not spell.
    # @rbs node: untyped
    #: (untyped) -> void
    def own_name(node)
      pairs = node[0] == :hash ? node[1]&.[](1) : node[1]
      listed = pairs.is_a?(Array) ? pairs : [] #: Array[untyped]
      entries = listed.select { _1.is_a?(Array) && _1[0] == :assoc_new }
      options = entries.to_h { |pair| [Reflect.option_name(pair[1]), pair[2]] } #: Hash[String?, untyped]
      return unless OWN.any? { options.key?(_1) }

      named = NAMING.filter_map { options[_1] }.map { Reflect.string_literal(_1) }
      # A hash made on its own or grown by a splat gets its partial elsewhere.
      return @any ||= node[0] == :hash || node.flatten.include?(:assoc_splat) if named.empty?
      return @any = true if named.any?(&:nil?)

      named.each { @own << File.basename(_1.to_s) }
    end
  end
end
