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
  # anywhere. A render whose locals the text does not spell, such as
  # `**options` or a computed key, may hand its partial any name. Such a
  # local is untyped, so a name too many loses a check and says nothing
  # false. A render inside a gem is not seen. The tests are left out: what a view test passes no page
  # passes. Reflect loads it in the app, so it needs nothing but Ripper.
  class HandedLocals
    # Folders at the top that hold no code that renders a page.
    ASIDE = %w[test spec features db vendor node_modules tmp log public storage coverage].freeze #: Array[String]

    # The options that hand a partial a local with the partial's own name.
    OWN = %w[object collection].freeze #: Array[String]

    # The options that name the partials those reach.
    NAMING = %w[partial layout].freeze #: Array[String]

    # The methods that render, and the options that hold the locals.
    RENDERS = %w[render render_to_string].freeze #: Array[String]
    LOCALS = "locals" #: String

    # @rbs @names: Set[String]
    # @rbs @open: Set[String]
    # @rbs @all: bool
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
      @open = Set.new
      @all = false
      @any = false
      trees.each { walk(_1, false) }
    end

    # Whether a render may hand the partial of the name in the folder a
    # local of the name given. A partial's own name is a local where a
    # render passes an object or a collection, and where it renders a
    # record, whose partial is `orders/_order` unless its class says
    # otherwise. `render "flash"` hands on no `flash`. A render whose
    # locals the text does not spell, as `render "row", options` or
    # `render "row", kind.to_sym => order`, may hand its partial any name.
    # @rbs partial: String
    # @rbs folder: String
    # @rbs name: String
    #: (String, String, String) -> bool
    def to?(partial, folder, name)
      return true if @all || @open.include?(partial) || @names.include?(name)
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
        # The app's own `render` hands on what it is given in its own way.
        @all ||= RENDERS.include?(node[0] == :def ? node[1][1] : node[3][1])
        return node.each { walk(_1, false) }
      when :method_add_block
        return walk_block(node, declaring)
      when :command
        return walk_arguments(node[2]) if declaring
        return walk_render(node[2]) if render?(node[1])
      when :command_call
        if render?(node[3])
          walk(node[1], declaring)
          return walk_render(node[4])
        end
      when :method_add_arg
        called = node[1].is_a?(Array) && node[1][0] == :fcall
        return walk_arguments(node[2]) if declaring && called
        return walk_render(node[2]) if called && render?(node[1][1])

        if node[1].is_a?(Array) && node[1][0] == :call && render?(node[1][3])
          walk(node[1][1], declaring)
          return walk_render(node[2])
        end
      when :bare_assoc_hash, :hash
        own_name(node)
        options_name(node)
      when :assoc_new
        # The name of a partial is no name of a local.
        return walk(node[1], false) if NAMING.include?(Reflect.option_name(node[1]).to_s) && Reflect.string_literal(node[2])
      when :@label then @names << node[1].delete_suffix(":")
      when :symbol
        # `send(:render, ...)`, and `options[:locals] = row`.
        @all ||= RENDERS.include?(node[1][1]) || node[1][1] == LOCALS
        spelled(node[1])
      when :array then spelled(node[1])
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
      # `render(*given)` and `render(...)` show nothing.
      if list.is_a?(Array) && %i[args_add_star args_forward].include?(list[0])
        @all = true
        return walk(list, false)
      end
      return walk(list, false) unless list.is_a?(Array) && list[0].is_a?(Array)
      if list[0][0] == :args_forward
        @all = true
        return
      end

      named = Reflect.string_literal(list[0])
      open_to([named]) if list.drop(1).any? { !spelled_out?(_1) }
      list.each_with_index { |item, index| walk(item, false) unless index.zero? && named }
    end

    # Whether the text spells each key of a render's locals.
    # @rbs node: untyped
    #: (untyped) -> bool
    def spelled_out?(node)
      return false unless node.is_a?(Array) && %i[hash bare_assoc_hash].include?(node[0])

      entries_of(node).all? do |pair|
        key = pair[1]
        next false unless pair[0] == :assoc_new
        next true if Reflect.option_name(key)

        content = key[1] if %i[dyna_symbol string_literal].include?(key[0])
        content.is_a?(Array) && content.size == 2 && content[0] == :string_content && content[1][0] == :@tstring_content
      end
    end

    # A render's `locals:` whose names the text does not spell.
    # @rbs node: untyped
    #: (untyped) -> void
    def options_name(node)
      options = entries_of(node).select { _1[0] == :assoc_new }.to_h { [Reflect.option_name(_1[1]), _1[2]] } #: Hash[String?, untyped]
      return if !options.key?(LOCALS) || spelled_out?(options[LOCALS])

      named = NAMING.filter_map { options[_1] }
      open_to(named.empty? ? [nil] : named.map { Reflect.string_literal(_1) })
    end

    # Any name may be a local of the partials, of every one where the text
    # does not name one.
    # @rbs partials: Array[String?]
    #: (Array[String?]) -> void
    def open_to(partials) = partials.each { |name| name ? @open << File.basename(name) : @all = true }

    # @rbs node: untyped
    #: (untyped) -> Array[untyped]
    def entries_of(node)
      pairs = node[0] == :hash ? node[1]&.[](1) : node[1]
      pairs.is_a?(Array) ? pairs.grep(Array) : []
    end

    # @rbs node: untyped
    #: (untyped) -> bool
    def render?(node) = node.is_a?(Array) && node[0] == :@ident && RENDERS.include?(node[1])

    # The names a symbol, a string, or a list such as `%i[session flash]`
    # spells.
    # @rbs node: untyped
    #: (untyped) -> void
    def spelled(node)
      return unless node.is_a?(Array)
      return node.each { |part| spelled(part) if part.is_a?(Array) && part[0].is_a?(Symbol) && part[0].start_with?("@") } unless node[0].is_a?(Symbol)

      name(node[1]) if node[0].start_with?("@") && node[1].is_a?(String)
    end

    # A name as Ruby reads it: Ripper gives the text with its escapes.
    # @rbs text: String
    #: (String) -> void
    def name(text)
      @names << (text.include?("\\") ? "\"#{text}\"".undump : text)
    rescue RuntimeError, EncodingError
      @all ||= text.match?(/\A(?:\w|\\.)+\z/m)
    end

    # The partials a hash with `object:` or `collection:` names, or any
    # partial where it names one the text does not spell.
    # @rbs node: untyped
    #: (untyped) -> void
    def own_name(node)
      entries = entries_of(node).select { _1[0] == :assoc_new }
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
