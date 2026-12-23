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
  # false. A render inside a gem is not seen. The tests are left out: what a
  # view test passes no page passes. Reflect loads it in the app, so it needs
  # nothing but Ripper.
  #
  # A page is no partial and gets a local from a render with `locals:` alone,
  # so there it follows the page that render names (to_page?).
  class HandedLocals
    # The options that hand a partial a local with the partial's own name.
    OWN = %w[object collection].freeze #: Array[String]

    # The options that name the partials those reach.
    NAMING = %w[partial layout spacer_template].freeze #: Array[String]

    # The methods that render, the last one Jbuilder's, which takes the
    # locals among its options.
    RENDERS = %w[render render_to_string partial!].freeze #: Array[String]

    # The option that holds the locals, and the one that names the local of
    # an object or a collection.
    LOCALS = "locals" #: String
    AS = "as" #: String

    # What Action View adds to the name of a collection's local.
    COUNTS = /_(?:counter|iteration)\z/ #: Regexp

    # Files that render no page, and give routes a name by `as:`.
    ROUTES = %r{(?:\A|/)config/routes(?:/|\.rb\z)} #: Regexp

    # The options that name the page a render gives its locals to.
    PAGES = %w[template action file].freeze #: Array[String]

    # @rbs @names: Set[String]
    # @rbs @pages: Hash[String?, Set[String]]
    # @rbs @open_pages: Set[String?]
    # @rbs @layouts: Set[String]
    # @rbs @first: Hash[untyped, String?]
    # @rbs @open: Set[String]
    # @rbs @all: bool
    # @rbs @own: Set[String]
    # @rbs @any: bool

    # @rbs root: String
    # @rbs templates: Array[untyped]
    #: (String, Array[untyped]) -> HandedLocals
    def self.read(root, templates)
      trees = Inputs.code(root).grep_v(ROUTES).filter_map do |path|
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
      @pages = Hash.new { |pages, page| pages[page] = Set.new }
      @open_pages = Set.new
      @layouts = Set.new
      first = {} #: Hash[untyped, String?]
      @first = first.compare_by_identity
      trees.each { walk(_1, false) }
    end

    # Whether a render may hand the partial of the name in the folder a
    # local of the name given. A partial's own name is a local where a
    # render passes an object or a collection. `render "flash"` hands on no
    # `flash`. The partial `orders/_order` is a record's own. A render whose
    # locals the text does not spell, as `render "row", options` or
    # `render "row", kind.to_sym => order`, may hand its partial any name,
    # and one whose options it does not spell may hand any partial any name.
    # @rbs partial: String
    # @rbs folder: String
    # @rbs name: String
    #: (String, String, String) -> bool
    def to?(partial, folder, name)
      return true if @all || @open.include?(partial) || @names.include?(name)
      return true if name.match?(COUNTS) && to?(partial, folder, name.sub(COUNTS, ""))
      return false unless partial == name

      @any || @own.include?(name) || File.basename(folder) == ActiveSupport::Inflector.pluralize(name)
    end

    # Whether a render may hand the page of the name in the folder a local of
    # the name given. A page is no partial: only a render with `locals:`
    # hands it any, so a name counts where such a render names the page, or
    # names none that the text spells. The layout around a page gets the
    # page's locals. Options made elsewhere count by the `locals` they are
    # written with, so `render(options)` alone hands a page nothing.
    # @rbs page: String
    # @rbs folder: String
    # @rbs name: String
    #: (String, String, String) -> bool
    def to_page?(page, folder, name)
      path = "#{folder}/#{page}"
      layout = folder.match?(%r{(?:\A|/)layouts(?:/|\z)}) || @layouts.include?(path) || @names.include?(path)
      targets = layout ? @pages.keys | @open_pages.to_a : [nil, page, path]
      targets.any? { @open_pages.include?(_1) || @pages.fetch(_1, nil)&.include?(name) }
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
      when :alias then @all ||= node[2].flatten.any? { RENDERS.include?(_1) }
      when :def, :defs
        name = node[0] == :def ? node[1][1] : node[3][1]
        @any ||= node.flatten.include?("to_partial_path") || name == "model_name"
        # The app's own `render` hands on what it is given in its own way.
        @all ||= RENDERS.include?(name)
        return node.each { walk(_1, false) }
      when :method_add_block
        return walk_block(node, declaring)
      when :command
        if declaring
          @layouts.merge(strings(node[2])) if node[1][1] == "layout"
          return walk_arguments(node[2])
        end
        return walk_render(node[1], node[2]) if render?(node[1])
      when :command_call
        if render?(node[3])
          walk(node[1], declaring)
          return walk_render(node[3], node[4])
        end
      when :method_add_arg
        called = node[1].is_a?(Array) && node[1][0] == :fcall
        if declaring && called
          @layouts.merge(strings(node[2])) if node[1][1][1] == "layout"
          return walk_arguments(node[2])
        end
        return walk_render(node[1][1], node[2]) if called && render?(node[1][1])

        if node[1].is_a?(Array) && node[1][0] == :call && render?(node[1][3])
          walk(node[1][1], declaring)
          return walk_render(node[1][3], node[2])
        end
      when :bare_assoc_hash, :hash
        own_name(node)
        options_name(node)
        page_locals(node)
        settle(node) if entries_of(node).any? { [*NAMING, *OWN, LOCALS, AS].include?(option_of(_1).to_s) }
      when :assoc_new
        option = Reflect.option_name(node[1])
        # The name of a partial or a page is no name of a local.
        if [*NAMING, *PAGES].include?(option.to_s) && (named = literal(node[2]))
          @layouts << named if option == "layout"
          return walk(node[1], false)
        end
        return walk(node[2], false) if [LOCALS, AS, *OWN].include?(option)
      when :@label then @names << node[1].delete_suffix(":")
      when :symbol
        # `send(:render, ...)`, `options[:locals] = row`, and
        # `options[:object] = order`.
        @all ||= [*RENDERS, LOCALS, AS].include?(node[1][1])
        @any ||= OWN.include?(node[1][1])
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
    # @rbs called: untyped
    # @rbs node: untyped
    #: (untyped, untyped) -> void
    def walk_render(called, node)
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

      first = list[0]
      named = literal(first)
      if hash?(first) then settle(first)
      elsif !text?(first) then @all = true
      elsif !list.drop(1).all? { spelled_out?(_1) } then open_to([named])
      end
      page = page_name(first) if text?(first)
      list.each { @first[_1] = page if hash?(_1) } if text?(first)
      list.each_with_index { |item, index| walk(item, false) unless index.zero? && named }
    end

    # The options of a render are settled where the text spells the name of
    # each: any other part, such as a splat, may bring `locals:`, `as:`, or
    # another `partial:`.
    # @rbs node: untyped
    #: (untyped) -> void
    def settle(node) = @all ||= !entries_of(node).all? { option_of(_1) }

    # @rbs pair: untyped
    #: (untyped) -> String?
    def option_of(pair) = pair[0] == :assoc_new ? Reflect.option_name(pair[1]) : nil

    # Whether the first argument of a render is a text, which names a partial.
    # Any other may be a hash of options, whatever the code calls it, and
    # Action View then reads no other argument.
    # @rbs node: untyped
    #: (untyped) -> bool
    def text?(node)
      return false unless node.is_a?(Array)
      return text?(node[1].is_a?(Array) && node[1][0].is_a?(Array) ? node[1].last : node[1]) if node[0] == :paren
      return node.drop(2).all? { text?(_1) } if node[0] == :ifop

      %i[string_literal symbol_literal dyna_symbol].include?(node[0])
    end

    # The partials a hash names, each nil where the text does not spell it,
    # or one nil where it names none.
    # @rbs node: untyped
    #: (untyped) -> Array[String?]
    def partials(node)
      named = entries_of(node).filter_map { [literal(_1[2])] if _1[0] == :assoc_new && NAMING.include?(Reflect.option_name(_1[1]).to_s) }.flatten(1)
      named.empty? ? [nil] : named
    end

    # A string with no escape in it, which Ripper gives as it is written.
    # @rbs node: untyped
    #: (untyped) -> String?
    def literal(node)
      text = Reflect.string_literal(node)
      text unless text&.include?("\\")
    end

    # @rbs node: untyped
    #: (untyped) -> bool
    def hash?(node) = node.is_a?(Array) && %i[hash bare_assoc_hash].include?(node[0])

    # Whether the text spells each key of a render's locals.
    # @rbs node: untyped
    #: (untyped) -> bool
    def spelled_out?(node)
      hash?(node) && entries_of(node).all? { |pair| pair[0] == :assoc_new && spelled?(pair[1]) }
    end

    # Whether the text spells a name whole, as a label, a symbol, or a
    # string.
    # @rbs node: untyped
    #: (untyped) -> bool
    def spelled?(node)
      return false unless node.is_a?(Array)
      return true if Reflect.option_name(node)

      content = node[1] if %i[dyna_symbol string_literal].include?(node[0])
      content.is_a?(Array) && content.size == 2 && content[0] == :string_content && content[1][0] == :@tstring_content
    end

    # A hash that hands on a local whose name the text does not spell: in
    # `locals:`, or as the name that `as:` gives an object or a collection,
    # whose counter has a name made of it.
    # @rbs node: untyped
    #: (untyped) -> void
    def options_name(node)
      options = entries_of(node).select { _1[0] == :assoc_new }.to_h { [Reflect.option_name(_1[1]), _1[2]] } #: Hash[String?, untyped]
      hidden = (options.key?(LOCALS) && !spelled_out?(options[LOCALS])) || (options.key?(AS) && !spelled?(options[AS]) && !none?(options[AS]))
      open_to(partials(node)) if hidden
    end

    # What a hash with `locals:` hands a page: to the one it names, or that
    # the text before it names, and else to any. One with `partial:` hands a
    # partial its locals and no page.
    # @rbs node: untyped
    #: (untyped) -> void
    def page_locals(node)
      options = entries_of(node).select { _1[0] == :assoc_new }.to_h { [Reflect.option_name(_1[1]), _1[2]] } #: Hash[String?, untyped]
      return if !options.key?(LOCALS) || options.key?("partial") || none?(options[LOCALS])

      pages = PAGES.select { options.key?(_1) }.map { page_name(options[_1]) }
      pages << @first[node] if @first.key?(node)
      pages << nil if pages.empty?
      names = entries_of(options[LOCALS]).map { local_name(_1) } if hash?(options[LOCALS])
      return @open_pages.merge(pages) if names.nil? || names.any?(&:nil?)

      pages.each { @pages[_1].merge(names.compact) }
    end

    # The page a render names, as a view's folder and name with no format,
    # or as a name alone; nil where the text does not spell it.
    # @rbs node: untyped
    #: (untyped) -> String?
    def page_name(node)
      path = literal(node) || Reflect.option_name(node) or return nil
      path = path.delete_prefix("/")
      folder, name = path.include?("/") ? [File.dirname(path), File.basename(path)] : [nil, path]
      name = name.sub(/\..*\z/, "")
      # A path of the file system names a folder of its own.
      folder.nil? || folder.include?("views") || folder.include?("..") ? name : "#{folder}/#{name}"
    end

    # The name of a local among the locals of a render, nil where the text
    # does not spell it.
    # @rbs pair: untyped
    #: (untyped) -> String?
    def local_name(pair)
      return nil unless pair[0] == :assoc_new

      key = pair[1]
      Reflect.option_name(key) || literal(key.is_a?(Array) && key[0] == :dyna_symbol ? [:string_literal, key[1]] : key)
    end

    # The strings among the arguments of a declaration.
    # @rbs node: untyped
    #: (untyped) -> Array[String]
    def strings(node)
      return [] unless node.is_a?(Array)

      (text = literal(node)) ? [text] : node.flat_map { strings(_1) }
    end

    # @rbs node: untyped
    #: (untyped) -> bool
    def none?(node) = node.is_a?(Array) && node[0] == :var_ref && node[1][0] == :@kw && node[1][1] == "nil"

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
      @all ||= RENDERS.include?(text)
      # `options[:locals] = row`, or a list of the options' names.
      @open_pages << nil if text == LOCALS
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
      own = OWN.any? { options.key?(_1) }
      layout_name(options, own) if options.key?("layout") && (own || options.key?("partial"))
      return unless own

      named = NAMING.filter_map { options[_1] }.map { literal(_1) }
      # A hash made on its own or grown by a splat gets its partial elsewhere.
      return @any ||= node[0] == :hash || node.flatten.include?(:assoc_splat) if named.empty?
      return @any = true if named.any?(&:nil?)

      named.each { @own << File.basename(_1.to_s) }
    end

    # The layout of a partial gets its locals: an object has the name of the
    # partial there, or one that the text does not give, as in
    # `partial: order, layout: "frame"`.
    # @rbs options: Hash[String?, untyped]
    # @rbs own: bool
    #: (Hash[String?, untyped], bool) -> void
    def layout_name(options, own)
      partial = literal(options["partial"])
      return open_to([literal(options["layout"])]) unless partial

      @names << File.basename(partial) if own
    end
  end
end
