# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "facts"
require_relative "assigned"
require_relative "guarded"
require_relative "held_blocks"
require_relative "helper_self"
require_relative "results"
require_relative "route_reach"
require_relative "view_variables"

module Sigfactory
  # Finds the templates that no render reaches while one of their instance
  # variables holds nil, though the controllers may write nil to it:
  #
  #   def create
  #     if @grant
  #       render :confirm
  #     else
  #       render :missing
  #     end
  #   end
  #
  # The view's class has one type for the variable, `Grant | nil`, which is
  # true of its templates together. Without this, `@grant.code` in the page of
  # `confirm` is refused, though every way to that page has tested the
  # variable.
  #
  # The renders of a template are the ones ViewVariables follows to say that a
  # write comes first, and whether the variable holds a value there is what
  # Guarded says of a read in the same place. A render that either of them
  # does not follow keeps the nil. No type is written from the answer: the
  # signature keeps the nil, and only the text that the checker reads for the
  # template leaves it out (Templates.with_locals).
  #
  # It is pure, as ViewVariables is, and knows nothing of the checker or files.
  class ViewHolds < ViewVariables::Decision
    # @rbs @walks: Hash[[String, String], Walk?]
    # @rbs @making: ^(String, Symbol) -> Walk
    # @rbs @run: Hash[String, String]
    # @rbs @open: bool?
    # @rbs @sent: Set[Symbol?]?
    # @rbs @later: Set[Symbol]?
    # @rbs @above: ^(String, String) -> bool
    # @rbs @unlisted: Array[String]
    # @rbs @cleared: Hash[[String, String], bool]

    # making gives the walk of Guarded for a class and a variable. others holds
    # the app's files that texts leaves out.
    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    # @rbs templates: Array[Facts::Template]
    # @rbs replaced: Set[Symbol]?
    # @rbs making: ^(String, Symbol) -> Walk
    # @rbs others: Hash[String, String]
    # @rbs above: ^(String, String) -> bool -- whether a library answers the method on the controller, under the def of the app
    # @rbs unlisted: Array[Symbol] -- the names of the defs that the booted app may not list for a controller: one object's, or a later one's
    #: (Hash[String, String], Facts, Array[Facts::Template], ?replaced: Set[Symbol]?, making: ^(String, Symbol) -> Walk, above: ^(String, String) -> bool, ?others: Hash[String, String], ?unlisted: Array[Symbol]) -> void
    def initialize(texts, facts, templates, making:, above:, replaced: nil, others: {}, unlisted: [])
      super(texts, facts, templates, replaced:)
      @run = texts.merge(others).reject { |path, _| HelperSelf.test?(path) }
      @making = making
      @above = above
      @unlisted = unlisted.map(&:to_s)
      @cleared = {}
      @walks = {}
    end

    # The finder for an app, whose walks read what Guarded reads for a def of a
    # controller: seen, written, truths, others, and replaced are those of
    # Guarded.notes.
    # @rbs files: Hash[String, String]
    # @rbs facts: Facts
    # @rbs templates: Array[Facts::Template]
    # @rbs seen: Set[[String, Symbol]]
    # @rbs written: Set[[String, Integer, String]]
    # @rbs truths: Set[[String, Integer, Integer, String]]
    # @rbs others: Hash[String, String]
    # @rbs replaced: Set[Symbol]?
    # @rbs above: ^(String, String) -> bool
    #: (Hash[String, String], Facts, Array[Facts::Template], above: ^(String, String) -> bool, ?seen: Set[[String, Symbol]], ?written: Set[[String, Integer, String]], ?truths: Set[[String, Integer, Integer, String]], ?others: Hash[String, String], ?replaced: Set[Symbol]?) -> ViewHolds
    def self.over(files, facts, templates, above:, seen: Set.new, written: Set.new, truths: Set.new, others: {}, replaced: nil)
      code = Assigned::Code.new(files, replaced:)
      truths = Guarded.library_only(truths, files, others)
      modules = Guarded.module_defs(files)
      unwalked = Guarded.unwalked(files, others, controllers: facts.controllers)
      callbacks = Guarded.callback_names([*files.values, *others.values])
      blocks = HeldBlocks.new([*files.values, *Assigned.run(others).values])
      strays = Guarded.strays(files, others, code, modules)
      making = ->(owner, name) { Walk.new(code, modules, facts.controllers, owner, name, seen:, written:, truths:, unwalked:, callbacks:, blocks:, strays:) } #: ^(String, Symbol) -> Walk
      new(files, facts, templates, making:, above:, replaced:, others:, unlisted: strays.defs.keys | strays.aliases.keys.compact)
    end

    # The variables of each template, by its path, that hold a value in every
    # render of it. names holds the ones that may be nil, by the view.
    # @rbs rows: Array[Results::Variable]
    # @rbs names: Hash[String, Array[String]]
    #: (Array[Results::Variable], Hash[String, Array[String]]) -> Hash[String, Array[String]]
    def held(rows, names)
      return {} if @moved || names.empty?

      @rows = rows.to_h { [[_1.owner, _1.name], _1] }
      places.open.each { rendered_names(_1) }
      found = @templates.to_h do |template|
        asked = names.fetch(Templates.view_class(template.owners, @facts.views), []) & @read.fetch(template.path).to_a
        [template.path, asked.select { |name| !given?(template, name) && safe(template, name).first }]
      end #: Hash[String, Array[String]]
      found.reject { |_, held| held.empty? }
    end

    private

    # Whether a template or a helper of the page's views writes the variable
    # too, which no walk of a controller follows.
    # @rbs template: Facts::Template
    # @rbs name: String
    #: (Facts::Template, String) -> bool
    def given?(template, name)
      types, unknown = given_by_helpers([template], name)
      @written.include?(name) || !unknown.nil? || types.any?
    end

    # The walk of the class that holds the variable's one type: the topmost
    # one that writes it. None where Rails may run a def of the app's that
    # writes it between the action and the page.
    # @rbs controller: Facts::Controller
    # @rbs name: String
    #: (Facts::Controller, String) -> Walk?
    def walk(controller, name)
      owner = row(controller.name, name)&.owner or return nil
      key = [owner, name] #: [String, String]
      walk = @walks.fetch(key) { @walks[key] = @code.classes.key?(owner) ? @making.call(owner, name.to_sym) : nil }
      walk unless walk.nil? || cleared?(controller, name, walk)
    end

    # Whether a def of the app's that can write the variable stands in place
    # of a method that a library answers on the controller, such as
    # `def default_render = (@grant = nil; super)`: Rails calls such a method
    # between the action and the page, where no walk of a def comes.
    # @rbs controller: Facts::Controller
    # @rbs name: String
    # @rbs walk: Walk
    #: (Facts::Controller, String, Walk) -> bool
    def cleared?(controller, name, walk)
      key = [controller.name, name] #: [String, String]
      return @cleared.fetch(key) if @cleared.key?(key)

      @cleared[key] = (controller.defined.keys | @unlisted).any? { walk.writes?(controller.name, _1.to_sym) && @above.call(controller.name, _1) }
    end

    # @rbs controller: Facts::Controller
    # @rbs action: String
    # @rbs found: Assigned::Def
    # @rbs probes: Array[Prism::CallNode]
    # @rbs ends: bool
    # @rbs name: String
    #: (Facts::Controller, String, Assigned::Def, Array[Prism::CallNode], bool, String) -> String?
    def written_at(controller, action, found, probes, ends, name)
      kept = "a render of #{controller.name.delete_prefix("::")}##{action} may find no value in #{name}"
      return kept if probes.any? { OutsideRenders::RENDERS.include?(_1.name) && ViewVariables.target(_1).kind == :unknown }

      walk = walk(controller, name) or return kept
      path = Path.new(walk, controller.name, name.to_sym, found.path, probes:, raising: ->(called) { raises_on_nil?(called) })
      last = path.run(found.node.body, entered?(controller, action, name))
      kept unless path.held? && !(ends && last.equal?(false))
    end

    # A layout runs around the pages of every action, so no one way leads to
    # it.
    # @rbs controller: Facts::Controller
    # @rbs name: String
    #: (Facts::Controller, String) -> bool
    def always_entered?(controller, name) = false

    # @rbs controller: Facts::Controller
    # @rbs action: String
    # @rbs name: String
    #: (Facts::Controller, String, String) -> bool
    def entered?(controller, action, name)
      walk = walk(controller, name) or return false
      found = @code.find(controller.name, action.to_sym)
      return !sent?(action) && walk.starts?(found.first, action.to_sym) if found

      !routed?(controller, action) || walk.leaves?(controller, action)
    end

    # Whether some text sends the action's name to an object, which may run the
    # action with no callback before it. A send on self that spells no name is
    # what the walk asks of the controller's own defs.
    # @rbs action: String
    #: (String) -> bool
    def sent?(action)
      sent = @sent ||= @run.each_value.with_object(Set.new) { |text, found| Guarded.sent_on_self(Trees.parse(text).value, found) } #: Set[Symbol?]
      sent.include?(action.to_sym)
    end

    # Whether a request can run an action that the controller has a page for
    # and no method, as Rails lets it: a route names it, or one takes its
    # controller or its action from the path, or code runs an action itself.
    # @rbs controller: Facts::Controller
    # @rbs action: String
    #: (Facts::Controller, String) -> bool
    def routed?(controller, action)
      @open = @facts.routes.any? { HelperSelf::OPEN_ROUTES.include?(_1.reason) } || RouteReach.runs_actions?(@run) if @open.nil?
      @open || @facts.routes.any? { _1.action == action && ["*", controller.name].include?(_1.controller) }
    end

    # @rbs controller: Facts::Controller
    # @rbs method: String
    # @rbs action: String
    # @rbs name: String
    #: (Facts::Controller, String, String, String) -> bool
    def written_before_callback?(controller, method, action, name)
      walk(controller, name)&.leaves?(controller, action, ahead: method) || false
    end

    # @rbs controller: Facts::Controller
    # @rbs action: String
    # @rbs node: Prism::DefNode
    # @rbs call: Prism::CallNode
    # @rbs start: bool
    # @rbs name: String
    #: (Facts::Controller, String, Prism::DefNode, Prism::CallNode, bool, String) -> bool
    def probed_written?(controller, action, node, call, start, name)
      walk = walk(controller, name) or return false
      found = @code.find(controller.name, action.to_sym) or return false
      path = Path.new(walk, controller.name, name.to_sym, found.last.path, probes: [call], raising: ->(called) { raises_on_nil?(called) })
      path.run(node.body, start)
      path.held?
    end

    # Whether a call of the name on nil raises, so what runs after it found a
    # value: the booted app says every method that nil has, and no text of the
    # app gives it one later.
    # @rbs name: Symbol
    #: (Symbol) -> bool
    def raises_on_nil?(name)
      answers = @facts.nil_answers or return false
      return false if answers.include?("method_missing") || answers.include?(name.to_s)

      later = @later ||= @run.each_value.select { _1.match?(NIL_CLASSES) }.flat_map { Assigned::Code.defined_names(Trees.parse(_1).value) }.to_set
      !later.include?(name) && !later.include?(:method_missing)
    end

    # The words of a text that may give nil a method: its class, or one above
    # it, opened or handed a module.
    NIL_CLASSES = /\b(?:NilClass|Object|Kernel|BasicObject)\b|\bnil\.(?:singleton_class|define_singleton_method|extend|instance_eval)\b/ #: Regexp
    private_constant :NIL_CLASSES

    # The walk of one variable, with where its defs start.
    class Walk < Guarded::Walk
      # @rbs @starts: Hash[[String, Symbol], bool]?

      # Whether every way into the class's def leaves the variable holding a
      # value.
      # @rbs klass: String
      # @rbs name: Symbol
      #: (String, Symbol) -> bool
      def starts?(klass, name)
        starts = @starts ||= settle(all_defs)
        starts.fetch([klass, name], false)
      end

      # Whether the callbacks that run for the action, or those ahead of the
      # one of the name, leave the variable holding a value.
      # @rbs controller: Facts::Controller
      # @rbs action: String
      # @rbs ahead: String?
      #: (Facts::Controller, String, ?ahead: String?) -> bool
      def leaves?(controller, action, ahead: nil) = guards?(controller, action, ahead:)
    end

    # One walk of a def that notes, at each of the calls it is given, whether
    # the variable holds a value there.
    class Path < Guarded::Path
      # @rbs @probes: Hash[Integer, bool?]
      # @rbs @raising: ^(Symbol) -> bool

      # @rbs walk: Guarded::Walk
      # @rbs klass: String
      # @rbs name: Symbol
      # @rbs path: String
      # @rbs probes: Array[Prism::CallNode]
      # @rbs raising: ^(Symbol) -> bool -- whether a call of the name on nil raises
      #: (Guarded::Walk, String, Symbol, String, probes: Array[Prism::CallNode], raising: ^(Symbol) -> bool) -> void
      def initialize(walk, klass, name, path, probes:, raising:)
        super(walk, klass, name, path, halts: true)
        @raising = raising
        @probes = probes.to_h { [_1.location.start_offset, nil] }
      end

      # Whether each call was reached, and always with a value there. A call
      # that the walk did not reach may stand where it does not look.
      #: () -> bool
      def held? = @probes.each_value.all? { _1.equal?(true) }

      private

      # A write in what is handed to the call, a block of `respond_to` among
      # it, may come before the render.
      # @rbs node: Prism::CallNode
      # @rbs state: Guarded::Path::state
      #: (Prism::CallNode, Guarded::Path::state) -> Guarded::Path::state
      def call(node, state)
        at = node.location.start_offset
        @probes[at] = state.equal?(true) && !writes?(node) && !@probes[at].equal?(false) if @probes.key?(at)
        after = super
        return after if after == :gone || !ours?(node.receiver) || node.safe_navigation? || writes?(node)

        # The call returned, so the variable was not nil.
        after || @raising.call(node.name)
      end
    end
  end
end
