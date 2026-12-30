# frozen_string_literal: true
# rbs_inline: enabled

require_relative "doubts/captured_self"
require_relative "doubts/layout_names"
require_relative "doubts/mail_folders"
require_relative "doubts/partial_places"
require_relative "doubts/view_writers"
require_relative "literal"
require "prism"
require "set"
require_relative "facts"
require_relative "assigned"
require_relative "results"
require_relative "checker/templates"
require_relative "closed_world"
require_relative "outside_renders"
require_relative "own_renders"
require_relative "trees"

module Sigfactory
  # Decides the type of each instance variable a template reads, from the
  # type decided for the same variable of the controllers whose view runs
  # the template. A controller hands its instance variables to the view
  # it renders with (view_assigns), and the view sets each on itself
  # (assign), so a template reads what its controller wrote before the
  # render. The type is the union of the controllers' types, and only
  # where every render of every template of the view that reads the
  # variable comes after a write of it in the controller: a render on a
  # path that has not written it reads nil, and the type would not say so.
  #
  # A render counts where the text settles which template it renders: a
  # template's own action, which renders it at its end, `render` with a
  # name written as a literal, and `mail` in a mailer's action. A render
  # whose template the text does not settle, one outside an action, and
  # one in another controller of the template's full name keep the
  # variable untyped, with the reason.
  #
  # Two further shapes settle. A
  # `respond_to` whose block the text settles, and whose every arm
  # performs a response that renders no template, is no render of any
  # page: an arm with no block, or a block that returns without
  # performing, still lets Rails render a template. A named-template
  # `render` in a method that is no action is typed only when every
  # call of that name anywhere in the texts sits in a def of a class in
  # the chain, that def is an action or an unconditional symbol
  # callback, and Assigned's flow shows the variable written before
  # that call on every path. A call in a class-body block, a module
  # def, a lambda, or another class keeps the variable untyped. A
  # `send`, `public_send`, `__send__`, or `method` in a controller or
  # a mailer can reach that method, including a send whose name is
  # not a literal, so those keep the variable untyped too. A send on
  # a model, or on a helper's other receiver, cannot call a
  # controller method. Any other render outside an action stays
  # untyped with the same reason.
  #
  # One further shape settles. A helper whose `render` the text does not name is
  # typed only when the helper forwards its parameters to that `render`, every call of the
  # helper in the texts and the templates is one this decision can see,
  # and every such call passes a literal template name. A splat, a
  # variable, a computed name, or a call the texts and the templates
  # do not show keeps the variable untyped with the same reason. A
  # `send`, `public_send`, `__send__`, or `method` on
  # self or with no receiver, in a controller, a helper, or a
  # template, can reach the helper, including a send whose name is
  # not a literal, so those keep the variable untyped too. A send on
  # a receiver that cannot be the view is no call of the helper. If
  # the texts and the templates show no call of the helper, and no
  # such send or method can reach it, the render does not run. A
  # literal that is not this template is no render of it. A literal
  # that is this template is a render of it, and the write still has
  # to come first.
  #
  # It is pure: the app's Ruby texts, the facts, the templates as Action
  # View runs them, and the controllers' variables in, the variables of
  # the view classes out. It knows Prism and the facts, and nothing of
  # the checker or files.
  module ViewVariables
    # The variables no controller gives the view: the protected ones of
    # Action Controller, which start with an underscore, and the buffer that
    # Action View sets on the view itself and the code of every ERB template
    # ends with. The buffer is no variable of the app's, so it is no row.
    PROTECTED = /\A@(?:_|output_buffer\z)/ #: Regexp

    # The calls that end the request without a render of the action's
    # template, as a `return` after them does.
    HALTING = %i[redirect_to redirect_back redirect_back_or_to head render raise fail].to_set.freeze #: Set[Symbol]

    # The variables of the view classes that may hold nil, by the view.
    # @rbs variables: Array[Results::Variable]
    #: (Array[Results::Variable]) -> Hash[String, Array[String]]
    def self.nilable(variables)
      found = variables.select { |row| (type = row.type) && row.owner.match?(OWNERS) && Results.arms(type).include?("nil") }
      found.group_by(&:owner).transform_values { |rows| rows.map(&:name).sort }
    end

    # The names of the view classes (Templates).
    OWNERS = /\A#{Templates::VIEWS}::|\A#{Templates::SHARED}::/ #: Regexp

    # The keys of `render` that render no template.
    NO_TEMPLATE = %i[json plain html body inline xml js nothing].to_set.freeze #: Set[Symbol]

    # The keys of `render` that render options alone, so the action's own
    # template.
    OPTIONS = %i[status layout locals formats content_type location variants].to_set.freeze #: Set[Symbol]

    # Where the view folder of a template's path starts.
    VIEWS = "app/views/" #: String
    # The templates Action View may take as a layout: one looked up under
    # `layouts/`, or named by a path this matches (Layouts#_normalize_layout).
    LAYOUT = /\blayouts/ #: Regexp

    # The classes of Rails that a controller or a mailer of the app ends in.
    ROOTS = %w[ActionController::Base ActionController::API ActionMailer::Base].freeze #: Array[String]

    # The calls on self that render the page of the action that runs.
    DEFAULTS = %i[default_render respond_with].freeze #: Array[Symbol]
    # The calls on self that can render a page.
    SELF_RENDERS = [*OutsideRenders::RENDERS, *DEFAULTS, :respond_to, :mail].freeze #: Array[Symbol]

    # Macros whose symbol argument names a callback Rails runs. A
    # `skip_*` does not call the method; it still names it, so a symbol
    # there is not a hidden caller.
    CALLBACK_MACROS = %i[
      before_action after_action around_action
      append_before_action prepend_before_action
      append_after_action prepend_after_action
      append_around_action prepend_around_action
      skip_before_action skip_after_action skip_around_action
    ].to_set.freeze #: Set[Symbol]

    # Visibility macros whose symbol argument only changes who can call
    # the method, and does not itself call it.
    VISIBILITY = %i[private protected public].to_set.freeze #: Set[Symbol]

    # Calls that end an arm of `respond_to` without a template, as the
    # library defines them.
    ARM_HALTS = %i[head redirect_to redirect_back redirect_back_or_to raise fail].to_set.freeze #: Set[Symbol]

    # What a render renders: the action's own template (:default), one by
    # its bare name (:action) or its full name (:template), a partial or
    # nothing (:other), or a template the text does not settle (:unknown).
    Target = Data.define(
      :kind, #: Symbol
      :name #: String?
    )

    # A call that can render a template, where it is written.
    Site = Data.define(
      :call, #: Prism::CallNode
      :path, #: String
      :owner, #: String?
      :def_node, #: Prism::DefNode?
      :target #: Target
    )

    # A place that renders a template: an action of a controller, with the
    # calls in it that render the template and whether its end does.
    Page = Data.define(
      :controller, #: String
      :owner, #: String
      :action, #: Symbol
      :found, #: Assigned::Def
      :calls, #: Array[Prism::CallNode]
      :ends #: bool
    )

    # @rbs texts: Hash[String, String]
    # @rbs facts: Facts
    # @rbs templates: Array[Facts::Template]
    # @rbs variables: Array[Results::Variable]
    # @rbs assignments: Array[Results::Assignment]
    # @rbs replaced: Set[Symbol]?
    #: (Hash[String, String], Facts, Array[Facts::Template], Array[Results::Variable], Array[Results::Assignment], ?replaced: Set[Symbol]?) -> Array[Results::Variable]
    def self.decide(texts, facts, templates, variables, assignments, replaced: nil)
      Decision.new(texts, facts, templates, replaced:).variables(variables, assignments)
    end

    # What a call of `render` renders, from its arguments.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Target
    def self.target(call)
      target_of(call.arguments&.arguments || [])
    end

    # What `render` with these arguments renders.
    # @rbs arguments: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Target
    def self.target_of(arguments)
      return Target.new(kind: :default, name: nil) if arguments.empty?

      first = arguments.fetch(0)

      if (name = literal(first))
        return Target.new(kind: name.include?("/") ? :template : :action, name: name.delete_prefix("/"))
      end
      return Target.new(kind: :unknown, name: nil) unless first.is_a?(Prism::KeywordHashNode) || first.is_a?(Prism::HashNode)

      keys = {} #: Hash[Symbol, Prism::Node]
      first.elements.each do |element|
        return Target.new(kind: :unknown, name: nil) unless element.is_a?(Prism::AssocNode) && element.key.is_a?(Prism::SymbolNode)

        keys[Literal.symbol(element.key.unescaped)] = element.value
      end
      return Target.new(kind: :other, name: nil) if keys.key?(:partial) || keys.keys.any? { NO_TEMPLATE.include?(_1) }

      %i[template action].each do |key|
        value = keys[key] or next
        named = literal(value) or return Target.new(kind: :unknown, name: nil)
        return Target.new(kind: key == :template || named.include?("/") ? :template : :action, name: named.delete_prefix("/"))
      end
      return Target.new(kind: :default, name: nil) if keys.keys.all? { OPTIONS.include?(_1) }

      Target.new(kind: :unknown, name: nil)
    end

    # A symbol or a string with no interpolation.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> String?
    def self.literal(node)
      case node
      when Prism::SymbolNode, Prism::StringNode then node.unescaped
      end
    end

    # Whether a `respond_to` on self is a block the text settles, whose
    # every arm performs a response that renders no template. A missing
    # block, an arm with no block, a variant arm, a statement that is no
    # arm, or an arm that can finish without performing all leave Rails
    # to render a template, so such a `respond_to` counts as a
    # render of the page.
    # `defined` is true for a name the app defines, because a def of
    # `head` or `render` may return without performing.
    # @rbs call: Prism::CallNode
    # @rbs defined: ^(Symbol) -> bool
    #: (Prism::CallNode, ?^(Symbol) -> bool) -> bool
    def self.no_template_respond?(call, defined = ->(_name) { false })
      return false unless call.name == :respond_to
      return false unless call.arguments.nil? || call.arguments.arguments.empty?
      return false if defined.call(:respond_to) || defined.call(:render)

      block = call.block
      return false unless block.is_a?(Prism::BlockNode)

      format = format_parameter(block) or return false
      body = block.body
      statements = body.is_a?(Prism::StatementsNode) ? body.body : (body ? [body] : []) #: Array[Prism::Node]
      return false if statements.empty?
      return false unless statements.all? { |statement| format_arm?(statement, format) }

      statements.all? { |arm| arm_without_template?(arm, defined) }
    end

    # The one required block parameter of a `respond_to` block.
    # @rbs block: Prism::BlockNode
    #: (Prism::BlockNode) -> Symbol?
    def self.format_parameter(block)
      params = block.parameters
      return nil unless params.is_a?(Prism::BlockParametersNode)

      inner = params.parameters
      return nil unless inner.is_a?(Prism::ParametersNode)
      return nil unless inner.requireds.size == 1 && inner.optionals.empty? && inner.posts.empty? &&
                        inner.keywords.empty? && inner.rest.nil? && inner.keyword_rest.nil? && inner.block.nil?

      required = inner.requireds.first
      required.name if required.is_a?(Prism::RequiredParameterNode)
    end

    # Whether the statement is `format.name` or `format.name { ... }` on
    # the block parameter, with no arguments: a variant chain is another
    # shape, and the text does not settle it here.
    # @rbs node: Prism::Node
    # @rbs format: Symbol
    #: (Prism::Node, Symbol) -> bool
    def self.format_arm?(node, format)
      return false unless node.is_a?(Prism::CallNode)
      return false unless node.arguments.nil? || node.arguments.arguments.empty?

      receiver = node.receiver
      receiver.is_a?(Prism::LocalVariableReadNode) && receiver.name == format
    end

    # Whether an arm performs a response that renders no template on
    # every path. An arm with no block is `format.html`, which leaves
    # Rails to render the template.
    # @rbs arm: Prism::Node
    # @rbs defined: ^(Symbol) -> bool
    #: (Prism::Node, ^(Symbol) -> bool) -> bool
    def self.arm_without_template?(arm, defined)
      return false unless arm.is_a?(Prism::CallNode)

      block = arm.block
      return false unless block.is_a?(Prism::BlockNode)
      return false unless block.parameters.nil?

      performed_without_template?(block.body, defined) == :ok
    end

    # How a piece of an arm ends: `:ok` when every path has performed a
    # response that renders no template, `:open` when a path can leave
    # the arm without performing, `:bad` when a path renders a template
    # or a template the text does not name.
    # @rbs node: Prism::Node?
    # @rbs defined: ^(Symbol) -> bool
    #: (Prism::Node?, ^(Symbol) -> bool) -> Symbol
    def self.performed_without_template?(node, defined)
      return :open if node.nil?

      case node
      when Prism::StatementsNode
        node.body.inject(:open) do |state, child|
          return :bad if state == :bad

          nxt = performed_without_template?(child, defined)
          state == :ok ? :ok : nxt
        end
      when Prism::ParenthesesNode then performed_without_template?(node.body, defined)
      when Prism::IfNode
        at = performed_without_template?(node.predicate, defined)
        return :bad if at == :bad
        return :ok if at == :ok

        meet_arm(performed_without_template?(node.statements, defined),
                 node.subsequent ? performed_without_template?(node.subsequent, defined) : :open)
      when Prism::UnlessNode
        at = performed_without_template?(node.predicate, defined)
        return :bad if at == :bad
        return :ok if at == :ok

        meet_arm(performed_without_template?(node.statements, defined),
                 node.else_clause ? performed_without_template?(node.else_clause, defined) : :open)
      when Prism::ElseNode then performed_without_template?(node.statements, defined)
      when Prism::BeginNode
        body = performed_without_template?(node.statements, defined)
        rescued = node.rescue_clause ? performed_without_template?(node.rescue_clause, defined) : :ok
        combined = meet_arm(body, rescued)
        ensured = performed_without_template?(node.ensure_clause&.statements, defined)
        return :bad if combined == :bad || ensured == :bad
        return :ok if ensured == :ok

        combined
      when Prism::RescueNode
        meet_arm(performed_without_template?(node.statements, defined),
                 node.subsequent ? performed_without_template?(node.subsequent, defined) : :open)
      when Prism::ReturnNode, Prism::BreakNode, Prism::NextNode
        inner = performed_without_template?(node.arguments, defined)
        inner == :ok ? :ok : :bad
      when Prism::CallNode
        halt = halt_without_template(node, defined)
        return halt if halt

        node.compact_child_nodes.each do |child|
          return :bad if performed_without_template?(child, defined) == :bad
        end
        :open
      else
        node.compact_child_nodes.each do |child|
          return :bad if performed_without_template?(child, defined) == :bad
        end
        :open
      end
    end

    # @rbs left: Symbol
    # @rbs right: Symbol
    #: (Symbol, Symbol) -> Symbol
    def self.meet_arm(left, right)
      return :bad if left == :bad || right == :bad
      return :ok if left == :ok && right == :ok

      :open
    end

    # `:ok` when the call is a library halt that renders no template,
    # `:bad` when it renders a template or a template the text does not
    # name, nil when it is no halt.
    # @rbs node: Prism::CallNode
    # @rbs defined: ^(Symbol) -> bool
    #: (Prism::CallNode, ^(Symbol) -> bool) -> Symbol?
    def self.halt_without_template(node, defined)
      return nil unless node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
      return :bad if defined.call(node.name) && (node.name == :render || ARM_HALTS.include?(node.name))

      if node.name == :render
        return no_template_render?(node) ? :ok : :bad
      end
      return :ok if ARM_HALTS.include?(node.name)
      return :bad if %i[respond_to mail].include?(node.name)

      nil
    end

    # Whether `render` names a key that renders no template, and does
    # not also name a partial.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.no_template_render?(call)
      return false unless target(call).kind == :other

      first = call.arguments&.arguments&.first
      return false unless first.is_a?(Prism::KeywordHashNode) || first.is_a?(Prism::HashNode)

      keys = first.elements.filter_map do |element|
        element.key.unescaped if element.is_a?(Prism::AssocNode) && element.key.is_a?(Prism::SymbolNode)
      end
      keys.any? { |key| NO_TEMPLATE.any? { |name| name.to_s == key } } && keys.none? { |key| key == "partial" }
    end

    # The instance variables a text reads and writes.
    # @rbs text: String
    #: (String) -> [Set[String], Set[String]]
    def self.variables_of(text)
      reads = Set.new #: Set[String]
      writes = Set.new #: Set[String]
      pending = [Trees.parse(text).value] #: Array[Prism::Node]
      while (node = pending.pop)
        case node
        when Prism::InstanceVariableReadNode then reads << node.name.to_s
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableTargetNode then writes << node.name.to_s
        when Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOrWriteNode
          reads << node.name.to_s
          writes << node.name.to_s
        end
        pending.concat(node.compact_child_nodes)
      end
      [reads, writes]
    end

    # The calls that run an action of a controller by its name, and the
    # methods of a controller that say what a name runs.
    DISPATCHERS = %i[action process dispatch process_action method_for_action action_missing _find_action_name].freeze #: Array[Symbol]
    private_constant :DISPATCHERS

    # Whether the text runs an action with no route, as
    # `ParcelsController.action(:page).call(env)` does, or changes what the
    # name of one runs. A def counts where it hands a name on (`super`).
    # @rbs text: String
    #: (String) -> bool
    def self.dispatches?(text)
      return false unless text.match?(/\b(?:#{DISPATCHERS.join("|")})\b/)

      pending = [Trees.parse(text).value] #: Array[Prism::Node]
      while (node = pending.pop)
        case node
        when Prism::CallNode
          first, second = node.arguments&.arguments
          return true if first && DISPATCHERS.include?(node.name)
          return true if (ClosedWorld::METHOD_OBJECTS.include?(node.name) || (second && ClosedWorld::SENDS.include?(node.name))) && (first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)) && DISPATCHERS.include?(Literal.symbol(first.unescaped))
        when Prism::DefNode
          return true if DISPATCHERS.include?(node.name) && (%i[method_for_action action_missing _find_action_name].include?(node.name) || !node.breadth_first_search { _1.is_a?(Prism::SuperNode) || _1.is_a?(Prism::ForwardingSuperNode) }.nil?)
        end
        pending.concat(node.compact_child_nodes)
      end
      false
    end

    # The decision for one run: what every template, controller, and
    # module the texts hold says, read once.
    class Decision
      # @rbs @facts: Facts
      # @rbs @templates: Array[Facts::Template]
      # @rbs @rows: Hash[[String, String], Results::Variable]
      # @rbs @code: Assigned::Code
      # @rbs @ahead: WrittenFirst?
      # @rbs @texts: Hash[String, String]
      # @rbs @sites: Array[Site]
      # @rbs @moved: bool
      # @rbs @folder_named: bool -- whether a text names the folder of a mail's page, or builds the options of a mail by keys that it computes
      # @rbs @folder_moved: bool -- whether a mail that names no folder may look in another one than its mailer's
      # @rbs @actions: Hash[String, Set[[String, Integer]]]
      # @rbs @controllers: Hash[String, Facts::Controller]
      # @rbs @read: Hash[String, Set[String]]
      # @rbs @written: Set[String]
      # @rbs @by_path: Hash[String, Facts::Template]
      # @rbs @may_run: Hash[String, Array[String]]
      # @rbs @early: Hash[[String, String], String]
      # @rbs @locals: Hash[[String, String], [String?]]
      # @rbs @writers: ViewWriters?
      # @rbs @layouts: Array[LayoutNames::Found]?
      # @rbs @places: PartialPlaces?
      # @rbs @pages: Hash[String, Array[Page]?] -- the places that render a template, by its path
      # @rbs @dispatches: bool
      # @rbs @away: Array[Site]? -- the renders in files that the check does not read
      # @rbs @rendered: Hash[PartialPlaces::Place, Array[String]?] -- what each open render may render
      # @rbs @lands: (^(String, String) -> bool)?
      # @rbs @mixed: (^(String, String) -> bool)?
      # @rbs @settled: (^(Results::Variable) -> Results::Variable)?
      # @rbs @safe: Hash[[String, String], [Array[String]?, String?]]
      # @rbs @writes: Hash[String, Array[Results::Assignment]]
      # @rbs @helper_targets: Hash[Site, Array[Target]?]
      # @rbs @helper_callers: Hash[Symbol, Array[{ path: String, def_node: Prism::DefNode?, call: Prism::CallNode, owner: String?, module: bool }]]

      # @rbs texts: Hash[String, String]
      # @rbs facts: Facts
      # @rbs templates: Array[Facts::Template]
      # @rbs replaced: Set[Symbol]?
      # @rbs ahead: WrittenFirst? -- which before_action writes a variable, by the def the booted app runs
      #: (Hash[String, String], Facts, Array[Facts::Template], ?replaced: Set[Symbol]?, ?ahead: WrittenFirst?) -> void
      def initialize(texts, facts, templates, replaced: nil, ahead: nil)
        @ahead = ahead
        @writes = {}
        @facts = facts
        @templates = templates.select(&:code)
        @rows = {}
        @texts = texts
        @code = Assigned::Code.new(texts, @templates, replaced:)
        @controllers = facts.controllers.to_h { [_1.name, _1] }
        @actions = facts.controllers.to_h do |controller|
          places = controller.actions.filter_map do |action|
            found = @code.find(controller.name, action.to_sym) or next
            place = [found.last.path, found.last.node.location.start_offset] #: [String, Integer]
            place
          end
          [controller.name, places.to_set]
        end
        @sites = texts.sort.flat_map { |path, text| sites(path, Trees.parse(text).value, nil, nil) }
        @sites.concat(outside_sites(texts.merge(@templates.to_h { [_1.path, _1.code.to_s] })))
        @folder_named = texts.each_value.any? { _1.include?("template_path") || MailFolders.computed?(_1) }
        @folder_moved = texts.each_value.any? { MailFolders.moved?(_1) }
        @moved = texts.any? { |_, text| OutsideRenders.moves_pages?(text) }
        @read = {}
        @written = Set.new
        @templates.each do |template|
          reads, writes = ViewVariables.variables_of(template.code.to_s)
          @read[template.path] = reads
          @written.merge(writes)
        end
        # A template that another template renders by its full name runs
        # in that view, which is not known here.
        @templates.each do |template|
          tree = Trees.parse(template.code.to_s).value
          sites(template.path, tree, nil, nil).each do |site|
            target = site.target
            next unless template_call?(site.call) && %i[unknown template].include?(target.kind)

            @sites << site.with(owner: nil, def_node: nil)
          end
        end
        @by_path = @templates.to_h { [_1.path, _1] }
        @safe = {}
        @may_run = {}
        @pages = {}
        @early = {}
        @locals = {}
        @writers = nil
        @layouts = nil
        @places = nil
        @rendered = {}
        @lands = nil
        @mixed = nil
        @settled = nil
        # By identity: a Site compares by its members, nodes among them,
        # and the sites are made once, above.
        targets = {} #: Hash[Site, Array[Target]?]
        @helper_targets = targets.compare_by_identity
        @helper_callers = {}
      end

      # Why a variable of a view may be read before a write, by the view and
      # the name, for the ones that `variables` last gave.
      attr_reader :early #: Hash[[String, String], String]

      # The rounds ask again with the rows and the writes of each round.
      # What the texts say of the renders does not change with them, and to
      # read it took seconds a round on a large app.
      # @rbs rows: Array[Results::Variable]
      # @rbs assignments: Array[Results::Assignment]
      # @rbs lands: ^(String, String) -> bool -- whether a write by code of the second class can land on an object of the first
      # @rbs settled: ^(Results::Variable) -> Results::Variable -- the variable with what a write by its name takes from it
      # @rbs mixed: ^(String, String) -> bool -- whether an object made of the first class itself may have the module in it
      #: (Array[Results::Variable], Array[Results::Assignment], ?lands: (^(String, String) -> bool)?, ?mixed: (^(String, String) -> bool)?, ?settled: (^(Results::Variable) -> Results::Variable)?) -> Array[Results::Variable]
      def variables(rows, assignments, lands: nil, mixed: nil, settled: nil)
        @early = {}
        @lands = lands
        @mixed = mixed
        @settled = settled
        @rows = rows.to_h { [[_1.owner, _1.name], _1] }
        @writes = assignments.group_by(&:name)
        # What a render of a record renders hangs on the types of the round.
        before = @rendered
        @rendered = {}
        places.open.each { rendered_names(_1) }
        unless @rendered == before
          @safe = {}
          @may_run = {}
          @pages = {}
        end
        classes = @templates.group_by { Templates.view_class(_1.owners, @facts.views) }
        classes.delete(Templates::ANY)
        classes.sort.flat_map do |view, members|
          names = members.flat_map { @read.fetch(_1.path).to_a }.uniq.sort.grep_v(PROTECTED)
          names.map do |name|
            type, reason = decide(view, members.select { @read.fetch(_1.path).include?(name) }, name)
            Results::Variable.new(owner: view, name: name, type: type, reason: reason)
          end
        end
      end

      # Takes the rows as an earlier run decided them, where no round gives
      # any: what `render @books` renders hangs on the type of @books. A row
      # with no type may hold what a write by its name gives.
      # @rbs rows: Array[Results::Variable]
      #: (Array[Results::Variable]) -> void
      def decided(rows)
        return if @settled

        @rows = rows.to_h { [[_1.owner, _1.name], _1] }
        @settled = ->(one) { row(one.owner, one.name).then { |held| held && held.type.nil? } ? one.with(type: nil) : one }
        @writes = @texts.flat_map { |path, text| text.include?("@") ? writes_in(path, Trees.of(text).value, nil) : [] }.group_by(&:name)
      end

      # The places that render each template of the view that reads the
      # variable, by its path, nil where one may be a place that is no action:
      # another method, a layout, or a render whose template the text does not
      # name. The variable has to be one that `variables` typed, so no template
      # writes it, and none is given where a template that may run in the
      # view calls a helper that does.
      # @rbs view: String
      # @rbs name: String
      # @rbs dispatches: bool -- whether code of the app runs an action that no route names
      # @rbs away: Hash[String, String] -- the Ruby of the app that the check does not read, as an initializer
      #: (String, String, ?dispatches: bool, ?away: Hash[String, String]) -> Hash[String, Array[Page]?]
      def pages(view, name, dispatches: true, away: {})
        @dispatches = dispatches
        @away ||= away_sites(away)
        return {} if @moved || @written.include?(name)

        members = @templates.select { Templates.view_class(_1.owners, @facts.views) == view && @read.fetch(_1.path).include?(name) }
        return {} if helpers_of(members).any? { |body| body.defs.each_value.any? { Assigned::Code.writes(_1.node).include?(name.to_sym) } } && written_beside?(members, name)

        members.to_h { |template| [template.path, @pages.key?(template.path) ? @pages[template.path] : @pages[template.path] = pages_of(template, Set.new)] }
      end

      private

      # @rbs members: Array[Facts::Template]
      #: (Array[Facts::Template]) -> Array[untyped]
      def helpers_of(members)
        names = members.flat_map(&:owners).uniq.flat_map { |owner| @facts.views.find { _1.owner == owner }&.helpers || [] }
        names.uniq.filter_map { @code.modules["::#{_1.delete_prefix("::")}"] }
      end

      # @rbs template: Facts::Template
      # @rbs seen: Set[String]
      #: (Facts::Template, Set[String]) -> Array[Page]?
      def pages_of(template, seen)
        return if !seen.add?(template.path) || rendered_away?(template)
        return pages_of_page(template) unless partial?(template)

        renderers = template.rendered_by
        return if renderers.nil? || renderers.empty?

        (renderers + further_places(template).map(&:path)).uniq.flat_map do |path|
          found = @by_path[path] or return nil
          pages_of(found, seen.dup) || (return nil)
        end
      end

      # The renders in files that the check does not read. An initializer may
      # give every controller a method that renders a page of any of them, as
      # `class ActionController::Base; def action_missing(*) = render(:show); end`
      # does, and no action comes before that one.
      # @rbs away: Hash[String, String]
      #: (Hash[String, String]) -> Array[Site]
      def away_sites(away)
        found = outside_sites(away)
        away.each do |path, text|
          sites(path, Trees.of(text).value, nil, nil).each { found << _1 if OutsideRenders::RENDERS.include?(_1.call.name) || DEFAULTS.include?(_1.call.name) } if text.include?("render")
        end
        found
      end

      # Whether one of those may render the template, by the last part of the
      # name it gives.
      # @rbs template: Facts::Template
      #: (Facts::Template) -> bool
      def rendered_away?(template)
        named = File.basename(template.path).sub(/\..*\z/, "").delete_prefix("_")
        (@away || []).any? do |site|
          name = site.target.name
          case site.target.kind
          when :unknown, :default then true
          when :other then partial?(template) && !site.call.arguments.nil? && site.call.arguments.slice.match?(/\bpartial\b/)
          else name.nil? || File.basename(name) == named
          end
        end
      end

      # @rbs template: Facts::Template
      #: (Facts::Template) -> Array[Page]?
      def pages_of_page(template)
        owner = template.owners.first
        controller = @controllers[owner.to_s] or return
        return unless template.owners.one? && template.path.start_with?(VIEWS)

        full = template.path.delete_prefix(VIEWS).sub(/\.[^\/]*\z/, "")
        return if full.match?(LAYOUT) || mailer?(controller.name)

        action = File.basename(full)
        family = family(controller.name)
        others = running(template, controller, action, family)
        return if others.is_a?(String)

        all = [controller, *others]
        outside = @sites.select { |site| (renders?(site, full, action, family) || from_afar?(site, full, action, family)) && all.none? { in_action?(site, _1.name) } }
        # An action of another controller may name the page in full.
        guests = @controllers.values.select { |one| outside.any? { in_action?(_1, one.name) } }
        return unless outside.all? { |site| site.target.kind == :template && guests.any? { in_action?(site, _1.name) } } && guests.none? { mailer?(_1.name) }

        found = all.flat_map { |one| pages_in(one, full, action) || (return nil) } + guests.flat_map { pages_named(_1, outside) }
        found unless found.empty?
      end

      # The actions of the controller that render the page, nil where one has
      # no def in the texts, or renders a page its text does not name.
      # @rbs controller: Facts::Controller
      # @rbs full: String
      # @rbs action: String
      #: (Facts::Controller, String, String) -> Array[Page]?
      def pages_in(controller, full, action)
        # Rails renders a page that has no action of its name too, with no code
        # of an action before it, where a request may name it.
        return if !controller.actions.include?(action) && routed?(controller.name, action)

        controller.actions.sort.filter_map do |each|
          own = each == action
          found = @code.find(controller.name, each.to_sym)
          if found.nil?
            return nil if own

            next
          end
          calls = action_sites(found.last, full, action, own, false)
          next if calls.empty? && !own
          return nil if calls.any? { |call| OutsideRenders::RENDERS.include?(call.name) && ViewVariables.target(call).kind == :unknown }

          Page.new(controller: controller.name, owner: found.first, action: each.to_sym, found: found.last, calls:, ends: own)
        end
      end

      # The actions of a controller that hold some of the renders.
      # @rbs controller: Facts::Controller
      # @rbs sites: Array[Site]
      #: (Facts::Controller, Array[Site]) -> Array[Page]
      def pages_named(controller, sites)
        controller.actions.sort.filter_map do |each|
          owner, found = @code.find(controller.name, each.to_sym)
          next if owner.nil? || found.nil?

          calls = sites.select { _1.path == found.path && _1.def_node&.location&.start_offset == found.node.location.start_offset }.map(&:call)
          Page.new(controller: controller.name, owner:, action: each.to_sym, found:, calls:, ends: false) unless calls.empty?
        end
      end

      # Whether a request may name the action: a route gives it, or gives no
      # one name, or other code of the app runs actions by name.
      # @rbs controller: String
      # @rbs action: String
      #: (String, String) -> bool
      def routed?(controller, action)
        return true if @dispatches || @code.find(controller, action.to_sym)

        @facts.routes.any? do |route|
          route.controller == "*" || (route.controller == controller && (route.action == action || route.reason == "the action is not fixed"))
        end
      end

      # The renders that no action and no method on self runs, each in no def,
      # so that no write comes before it. It counts as a render of every page
      # it can name, and one that a send runs names none.
      # @rbs texts: Hash[String, String]
      #: (Hash[String, String]) -> Array[Site]
      def outside_sites(texts)
        inherited = OutsideRenders.stored_in(texts.values)
        found = texts.sort.flat_map { |path, text| OutsideRenders.scan(text, inherited).map { [path, _1] } } #: Array[[String, OutsideRenders::Found]]
        handed = found.any? { |_, each| !each.named } && texts.each_value.any? { OutsideRenders.hands_on?(_1) }
        own = OwnRenders.new(texts)
        found.filter_map do |path, each|
          next unless each.named || (handed && !own.own?(path, each.call))

          target = each.sent ? Target.new(kind: :unknown, name: nil) : ViewVariables.target(each.call)
          # Which views a partial runs in, the facts say.
          next if target.kind == :other

          Site.new(call: each.call, path:, owner: rendering(each.call), def_node: nil, target:)
        end
      end

      # The one controller that the first constant of a render's receiver
      # names, as in `HeldController.renderer.render(:show)`.
      # @rbs call: Prism::CallNode
      #: (Prism::CallNode) -> String?
      def rendering(call)
        receiver = root(call)
        return nil unless receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)

        named = "::#{receiver.slice.delete_prefix("::")}"
        found = @controllers.keys.select { _1.end_with?(named) }
        found.first if found.one?
      end

      # What the first call of a chain stands on.
      # @rbs node: Prism::Node?
      #: (Prism::Node?) -> Prism::Node?
      def root(node) = node.is_a?(Prism::CallNode) ? root(node.receiver) : node

      # The type of the variable in the view, or nil and the reason.
      # @rbs view: String
      # @rbs members: Array[Facts::Template]
      # @rbs name: String
      #: (String, Array[Facts::Template], String) -> [String?, String?]
      def decide(view, members, name)
        left = "so sigfactory leaves it untyped"
        return [nil, "a template writes it too, #{left}"] if @written.include?(name)
        return [nil, "a text of the app changes the folders a controller finds its pages in, #{left}"] if @moved

        given, unknown = given_by_helpers(members, name)
        return [nil, "#{unknown}, #{left}"] if unknown

        owners = [] #: Array[String]
        early = nil #: String?
        members.sort_by(&:path).each do |template|
          found, reason = safe(template, name)
          unless found
            early ||= reason
            found = may_run(template)
          end
          owners |= found
        end
        # A render that may come before the write reads nil.
        given |= ["nil"] if early
        @early[[view, name]] = early if early
        types = owners.sort.map do |owner|
          row = row(owner, name)
          if row.nil? && early
            other = written_unseen(owner, name)
            return [nil, "#{early}, and #{other}, #{left}"] if other

            next "nil"
          end
          return [nil, "#{owner.delete_prefix("::")} never writes it, #{left}"] unless row
          type = row.type
          return [nil, "#{owner.delete_prefix("::")} leaves #{name} untyped, #{left}"] unless type

          type = written(row, type)
          # In the view's class, self would be the view.
          type = CapturedSelf.copied(type, row.owner) or return [nil, "the type of #{name} in #{owner.delete_prefix("::")} speaks of its own object, #{left}"]
          type
        end
        return [nil, "no controller renders a template of #{view.delete_prefix("::")} that reads it, #{left}"] if types.empty?

        type = Results.union(types + given)
        return [nil, "#{early}, #{left}"] if early && type == "nil"

        # The checker narrows no instance variable, so a guarded read of a
        # value that can be nil would be flagged, unless the template reads
        # it through a local, which nothing may write behind its back.
        if Results.arms(type).include?("nil") && (why = unnarrowed(members, name))
          return [nil, "it can be nil (`#{type}`), and #{why}, #{left}"]
        end

        Results.typed(type, "its type", ", #{left}")
      end

      # The types of what the helpers of a view that the members run in write
      # to the variable, on the view itself, or none and the reason that one
      # is not known.
      # @rbs members: Array[Facts::Template]
      # @rbs name: String
      #: (Array[Facts::Template], String) -> [Array[String], String?]
      def given_by_helpers(members, name)
        helpers = members.flat_map(&:owners).uniq.flat_map do |owner|
          @facts.views.find { _1.owner == owner }&.helpers || []
        end
        given = [] #: Array[String]
        helpers.uniq.sort.each do |helper|
          own = "::#{helper.delete_prefix("::")}"
          body = @code.modules[own] or next
          next unless body.defs.each_value.any? { Assigned::Code.writes(_1.node).include?(name.to_sym) }

          writes = @writes.fetch(name, []).select { _1.owner == own }
          types = writes.map { |write| CapturedSelf.copied(write.type, own) || "untyped" }
          return [[], "the helper #{helper} writes it on the view"] if types.empty? || types.any? { Results.arms(_1).include?("untyped") }

          given |= types
        end
        [given, nil]
      end

      # Whether self in the class or module may be a view.
      # @rbs one: String
      #: (String) -> bool
      def on_view?(one)
        lands = @lands or return true
        # The one class of a template that several controllers render is in
        # RBS alone: at run time it is the view of each of them.
        @facts.views.any? { |view| lands.call("#{Templates::VIEWS}#{view.owner}", one) }
      end

      # Why the checker would not see a test of the variable in the members,
      # or nil: a template that no local can stand in for it in, or one of the
      # same views that calls a helper which writes the variable meanwhile.
      # @rbs members: Array[Facts::Template]
      # @rbs name: String
      #: (Array[Facts::Template], String) -> String?
      def unnarrowed(members, name)
        odd = members.find { |one| (@locals[[one.path, name]] ||= [Templates.local_of(one.code.to_s, name)]).first.nil? }
        return "the checker does not narrow it after a test in #{odd.path}" if odd

        written_meanwhile(members, name)
      end

      # What may write the variable while one of the templates renders, or nil:
      # a template of the same views that calls a helper which does.
      # @rbs members: Array[Facts::Template]
      # @rbs name: String
      #: (Array[Facts::Template], String) -> String?
      def written_meanwhile(members, name)
        writers = @writers ||= ViewWriters.new(@texts) { |one| on_view?(one) }
        names = writers.names(name) or return "a method of the app that writes it may run after a test"
        return if names.empty?

        owners = members.flat_map(&:owners).to_set
        found = @templates.find { |one| (one.owners.empty? || one.owners.any? { owners.include?(_1) }) && ViewWriters.run_by?(one.code.to_s, names) }
        "#{found.path} may change it after a test" if found
      end

      # Whether a template that may run in the views of these ones, whatever
      # folder it is in, calls a helper that writes the variable, as
      # `render @order.line_items` runs the page of a line item.
      # @rbs members: Array[Facts::Template]
      # @rbs name: String
      #: (Array[Facts::Template], String) -> bool
      def written_beside?(members, name)
        writers = @writers ||= ViewWriters.new(@texts) { |one| on_view?(one) }
        names = writers.names(name) or return true
        return false if names.empty?

        owners = members.flat_map(&:owners).uniq
        owners.empty? || @templates.any? do |one|
          ViewWriters.run_by?(one.code.to_s, names) && (one.owners.empty? || (one.owners | may_run(one)).intersect?(owners))
        end
      end

      # The controllers whose views may run the template, whatever the order
      # of their writes: all of them where no text says which.
      # @rbs template: Facts::Template
      #: (Facts::Template) -> Array[String]
      def may_run(template) = @may_run[template.path] ||= read_may_run(template, Set.new)

      # @rbs template: Facts::Template
      # @rbs seen: Set[String]
      #: (Facts::Template, Set[String]) -> Array[String]
      def read_may_run(template, seen)
        return [] unless seen.add?(template.path)

        if partial?(template)
          renderers = template.rendered_by || []
          return placed(template, seen) if renderers.empty?

          known = renderers.flat_map { |one| one.start_with?("::") ? running_views(one) : views_of(one, seen) }
          return further_places(template).reduce(known.uniq) { |found, place| found | views_at(place.path, place.owner, place.def_node, place.module, seen, Set.new) }
        end
        owner = template.owners.first
        return @controllers.keys unless owner && template.owners.size == 1 && @controllers.key?(owner) && template.path.start_with?(VIEWS)

        full = template.path.delete_prefix(VIEWS).sub(/\.[^\/]*\z/, "")
        return layout_users(full, owner) if full.match?(LAYOUT)

        family = family(owner)
        action = File.basename(full)
        others = @sites.select do |site|
          renders?(site, full, action, family) || from_afar?(site, full, action, family)
        end
        (running_views(owner) + others.flat_map { |site| @by_path.key?(site.path) ? views_of(site.path, seen) : running_views(site.owner) }).uniq
      end

      # Whether a render that no class near the page's controller holds may be
      # one of the page, since it may name the page in full: `render(name)`
      # with a name the text does not give, or a mail whose folder and name
      # the text gives, or may give.
      # @rbs site: Site
      # @rbs full: String
      # @rbs action: String
      # @rbs family: Set[String]
      #: (Site, String, String, Set[String]) -> bool
      def from_afar?(site, full, action, family)
        return mails?(site, full) if site.call.name == :mail
        return false if site.target.kind != :unknown || renders?(site, full, action, family)

        helper_targets(site)&.any? { |one| page_target?(one, full, action) } != false
      end

      # Whether a mail may take the page for its text. A mailer looks in its
      # own folder unless `template_path:` names another, so a mail given a
      # hash that the text does not show counts only in an app that writes
      # that name somewhere, and one that names no folder only where a text
      # moves a mailer's pages for all its mails (MailFolders).
      # @rbs site: Site
      # @rbs full: String
      #: (Site, String) -> bool
      def mails?(site, full)
        given = site.call.arguments&.arguments || []
        pairs = given.flat_map { |one| one.is_a?(Prism::KeywordHashNode) || one.is_a?(Prism::HashNode) ? one.elements : [nil] }
        named = {} #: Hash[String, Prism::Node]
        pairs.each do |pair|
          return @folder_named unless pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode)

          named[key.unescaped] = pair.value
        end
        path, name = %w[template_path template_name].map { named.fetch(_1, nil) }
        return false unless path || @folder_moved

        folder = path && ViewVariables.literal(path)
        page = name && ViewVariables.literal(name)
        (folder.nil? || folder == File.dirname(full)) && (page.nil? || page == File.basename(full))
      end

      # The controllers in whose views a partial may run that not every known
      # render settles: those of each place that may render it, and those of
      # its folder, where a library's page may ask for it by its bare name.
      # @rbs template: Facts::Template
      # @rbs seen: Set[String]
      #: (Facts::Template, Set[String]) -> Array[String]
      def placed(template, seen)
        owner = template.owners.first
        return @controllers.keys unless owner && template.owners.one? && @controllers.key?(owner) && template.path.start_with?(VIEWS) && @facts.templates.all?(&:code)

        (places.named(PartialPlaces.name(template.path)) + open_places(template)).uniq.reduce(running_views(owner)) do |found, place|
          found | views_at(place.path, place.owner, place.def_node, place.module, seen, Set.new)
        end
      end

      #: () -> PartialPlaces
      def places
        @places ||= PartialPlaces.new(@texts.merge(@templates.to_h { [_1.path, _1.code.to_s] })) do |one|
          on_view?(one) || @facts.views.any? { |view| @lands&.call(view.owner, one) }
        end
      end

      # The places that may render the partial beside the callers in the facts,
      # which hold each template and controller that spells it.
      # @rbs template: Facts::Template
      #: (Facts::Template) -> Array[PartialPlaces::Place]
      def further_places(template)
        full = template.path.delete_prefix(VIEWS).sub(%r{(\A|/)_([^/]*)\z}, '\1\2').sub(/\.[^\/]*\z/, "")
        spelled = places.named(PartialPlaces.name(template.path)).select do |place|
          text = place.given && PartialPlaces.literal(place.given)
          next true unless text

          # A name with no folder is looked up in the folders of the page's
          # controller, which the facts have done for a template.
          text.include?("/") ? text.delete_prefix("/").sub(/\..*\z/, "") == full : !@by_path.key?(place.path)
        end
        (spelled + open_places(template)).uniq
      end

      # The renders that do not spell what they render and may render the
      # partial: not one whose value is known to name others.
      # @rbs template: Facts::Template
      #: (Facts::Template) -> Array[PartialPlaces::Place]
      def open_places(template)
        name = PartialPlaces.name(template.path)
        places.open.reject { |place| rendered_names(place)&.none?(name) }
      end

      # Until the names of a place are known, they may be any: what a place
      # renders can hang on the views that it is in, and those on it.
      # @rbs place: PartialPlaces::Place
      #: (PartialPlaces::Place) -> Array[String]?
      def rendered_names(place)
        return @rendered[place] if @rendered.key?(place)

        @rendered[place] = nil
        @rendered[place] = rendered_at(place)
      end

      # The names of the partials that a render of a value may render, nil
      # where that is not known: an instance variable that every write gives a
      # literal, or that holds records, which name the partial of their class,
      # and a helper that hands its own argument on.
      # @rbs place: PartialPlaces::Place
      #: (PartialPlaces::Place) -> Array[String]?
      def rendered_at(place)
        given = place.given
        if given.is_a?(Prism::InstanceVariableReadNode)
          name = given.name.to_s
          owners = views_at(place.path, place.owner, place.def_node, place.module, Set.new, Set.new)
          return if owners.any? { set_by_name?(_1, name) }

          return names_kept(name) || names_of_records(owners, name)
        end

        node = place.def_node
        return unless place.module && node && @code.modules.key?(place.owner.to_s)
        return if helper_opaque_reach?(node.name) || helper_named_elsewhere?(node.name)

        callers = helper_callers(node.name)
        return [] if callers.empty?

        return unless given && hands_first_on?(node, given) && callers.all? { settled_helper_caller?(_1) }

        callers.flat_map { |caller| PartialPlaces.names(caller.fetch(:call).copy(name: :render)) || (return nil) }
      end

      # Whether a def renders its own first argument, or all of them.
      # @rbs node: Prism::DefNode
      # @rbs given: Prism::Node
      #: (Prism::DefNode, Prism::Node) -> bool
      def hands_first_on?(node, given)
        calls = [node] #: Array[Prism::Node]
        while (one = calls.pop)
          return forwarded_render?(node, one) if one.is_a?(Prism::CallNode) && PartialPlaces::RENDERS.include?(one.name) && one.arguments&.arguments&.any? { _1.equal?(given) }

          calls.concat(one.compact_child_nodes)
        end
        false
      end

      # The names that the literals written to an instance variable give, as
      # `@above = "active"` or `@above = { partial: "active" }`.
      # @rbs name: String
      #: (String) -> Array[String]?
      def names_kept(name)
        nodes = [*@texts.values, *@templates.map { _1.code.to_s }].select { _1.include?(name) }.flat_map { Assigned::Code.write_nodes(Trees.parse(_1).value) }
        nodes = nodes.select { Assigned::Code.written_names([_1]).include?(name.to_sym) }
        return if nodes.empty? || changed_elsewhere?(name)

        nodes.flat_map do |node|
          value = node.value if node.is_a?(Prism::InstanceVariableWriteNode) || node.is_a?(Prism::InstanceVariableOrWriteNode)
          value = value.elements.find { _1.is_a?(Prism::AssocNode) && _1.key.slice == "partial:" }&.then { _1.value if _1.is_a?(Prism::AssocNode) } if value.is_a?(Prism::HashNode)
          text = value && PartialPlaces.literal(value) or return
          text.empty? ? [] : [PartialPlaces.name(text)]
        end
      end

      # What a test of a name calls on it.
      TESTS = %i[nil? present? blank? ! == !=].to_set.freeze #: Set[Symbol]

      # Whether a literal in the variable may hold other text by the time it is
      # rendered: a writer of its name gives one, or it is read anywhere but in
      # a render and in a test, as `@above << "row"` reads it.
      # @rbs name: String
      #: (String) -> bool
      def changed_elsewhere?(name)
        bare = Regexp.escape(name.delete_prefix("@"))
        [*@texts.values, *@templates.map { _1.code.to_s }].any? do |text|
          next false unless text.include?(name.delete_prefix("@"))
          next true if text.scrub.match?(/\battr(?:_accessor|_writer)?\b[^\n]*\b#{bare}\b/)

          text.include?(name) && read_elsewhere?(Trees.of(text).value, name.to_sym)
        end
      end

      # @rbs tree: Prism::Node
      # @rbs name: Symbol
      #: (Prism::Node, Symbol) -> bool
      def read_elsewhere?(tree, name)
        known = [] #: Array[Prism::Node?]
        nodes = [tree] #: Array[Prism::Node]
        while (node = nodes.pop)
          case node
          when Prism::CallNode
            known << node.receiver if TESTS.include?(node.name)
            if PartialPlaces::RENDERS.include?(node.name)
              given = node.arguments&.arguments || []
              known.concat(given)
              given.each { |one| one.elements.each { known << _1.value } if one.is_a?(Prism::KeywordHashNode) }
            end
          when Prism::IfNode, Prism::UnlessNode then known << node.predicate
          when Prism::AndNode then known << node.left
          when Prism::InstanceVariableReadNode then return true if node.name == name && known.none? { _1.equal?(node) }
          end
          nodes.concat(node.compact_child_nodes)
        end
        false
      end

      # The names of the partials of the records that an instance variable
      # holds in the views of the place.
      # @rbs owners: Array[String]
      # @rbs name: String
      #: (Array[String], String) -> Array[String]?
      def names_of_records(owners, name)
        # A class may name another partial, or an inflection its own words.
        return if @texts.each_value.any? { _1.match?(/to_partial_path|\bacronym\b/) }

        types = owners.filter_map do |owner|
          row = row(owner, name)
          # A class above the one that writes the variable holds nil there,
          # and a render of nil raises.
          next if row.nil? && written_unseen(owner, name).nil?

          row&.type or return
        end
        return if types.empty?

        types.flat_map { Results.arms(_1) }.uniq.reject { _1 == "nil" }.flat_map do |arm|
          model = arm[/\A(?:::Array\[)?::([\w:]+?)(?:::ActiveRecord_(?:Relation|AssociationRelation|Associations_(?:Unsaved)?CollectionProxy))?\]?\z/, 1]
          return unless model && @facts.models.any? { _1.name.delete_prefix("::") == model }

          ["::#{model}", *@code.family("::#{model}")].uniq.map do |one|
            one.split("::").last.to_s.gsub(/([A-Z\d]+)(?=[A-Z][a-z])|([a-z\d])(?=[A-Z])/) { "#{_1}_" }.downcase
          end
        end
      end

      # Whether code may write the variable of the class by its name.
      # @rbs owner: String
      # @rbs name: String
      #: (String, String) -> bool
      def set_by_name?(owner, name)
        settled = @settled
        !settled.nil? && settled.call(Results::Variable.new(owner:, name:, type: "nil", reason: nil)).type.nil?
      end

      # The controllers whose views the code at a place may render in: the
      # template's, the class's own, or those of each caller of a helper.
      # @rbs path: String
      # @rbs owner: String?
      # @rbs node: Prism::DefNode?
      # @rbs in_module: bool
      # @rbs seen: Set[String] -- the templates read on the way
      # @rbs helpers: Set[Symbol] -- the helpers read on the way
      #: (String, String?, Prism::DefNode?, bool, Set[String], Set[Symbol]) -> Array[String]
      def views_at(path, owner, node, in_module, seen, helpers)
        return views_of(path, seen) if @by_path.key?(path)
        return running_views(owner) unless in_module && owner && node && @code.modules.key?(owner)

        name = node.name
        return [] unless helpers.add?(name)
        return @controllers.keys if helper_opaque_reach?(name) || helper_named_elsewhere?(name)

        hosts = @controllers.keys.select { @code.chain(_1).include?(owner) }.flat_map { running_views(_1) }
        helper_callers(name).reduce(hosts) do |found, caller|
          found | views_at(caller.fetch(:path), caller.fetch(:owner), caller.fetch(:def_node), caller.fetch(:module), seen, helpers)
        end
      end

      # A template renders another in its own view.
      # @rbs path: String
      # @rbs seen: Set[String]
      #: (String, Set[String]) -> Array[String]
      def views_of(path, seen)
        template = @by_path[path] or return @controllers.keys
        read_may_run(template, seen)
      end

      # The controllers whose objects run code of a class, all of them where
      # it is none of theirs.
      # @rbs owner: String?
      #: (String?) -> Array[String]
      def running_views(owner)
        return @controllers.keys unless owner && @controllers.key?(owner)

        family(owner).select { @controllers.key?(_1) }.to_a
      end

      # The writes a text shows, each with the class around it, or none where
      # a block may run on another object, as one of class_eval does.
      # @rbs path: String
      # @rbs node: Prism::Node
      # @rbs owner: String?
      #: (String, Prism::Node, String?) -> Array[Results::Assignment]
      def writes_in(path, node, owner)
        inside = owner
        if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
          own = node.constant_path.slice
          inside = own.start_with?("::") ? own : "#{owner}::#{own}"
        elsif node.is_a?(Prism::SingletonClassNode) || (node.is_a?(Prism::CallNode) && node.block && node.name.match?(/eval|exec|\Anew\z|define/)) then inside = nil
        end
        found = Assigned::Code.written_names([node]).map { Results::Assignment.new(path:, line: node.location.start_line, owner:, name: _1.to_s, type: "untyped", input: nil, within: nil, singleton: false, built: false) }
        node.compact_child_nodes.reduce(found) { |all, child| all + writes_in(path, child, inside) }
      end

      # What may write the variable on a controller that has no row for it,
      # or nil where nothing does, so that a read gives nil: a write of the
      # texts that lands on it, a signature's declaration, or a library's
      # class or module that is not Rails' own.
      # @rbs owner: String
      # @rbs name: String
      #: (String, String) -> String?
      def written_unseen(owner, name)
        chain = @code.chain(owner)
        into = @mixed
        write = @writes.fetch(name, []).find do |each|
          writer = each.owner or next true
          chain.include?(writer) || (@code.modules.key?(writer) && (into.nil? || into.call(owner, writer)))
        end
        return "the write at #{write.path}:#{write.line} may land on #{owner.delete_prefix("::")}" if write

        return "a write by its name may land on #{owner.delete_prefix("::")}" if set_by_name?(owner, name)

        klass = owner.delete_prefix("::")
        seen = Set.new #: Set[String]
        until ROOTS.include?(klass)
          found = @facts.namespace(klass) if seen.add?(klass)
          return "#{klass}, a class of a library, may write it" unless found

          mixed = [*found.includes, *found.prepends].map { "::#{_1.delete_prefix("::")}" }.find { !@code.modules.key?(_1) && !@facts.namespace(_1.delete_prefix("::")) }
          return "#{mixed.delete_prefix("::")}, a module of a library, may write it" if mixed

          klass = found.superclass.to_s.delete_prefix("::")
        end
        nil
      end

      # The controllers whose views run the template on a path that wrote
      # the variable first, or nil and why a render can come first.
      # @rbs template: Facts::Template
      # @rbs name: String
      # @rbs seen: Set[String]
      #: (Facts::Template, String, ?Set[String]) -> [Array[String]?, String?]
      def safe(template, name, seen = Set.new)
        key = [template.path, name] #: [String, String]
        return @safe.fetch(key) if @safe.key?(key)
        return [nil, "#{template.path} renders itself"] unless seen.add?(template.path)

        @safe[key] = partial?(template) ? safe_partial(template, name, seen) : safe_page(template, name)
      end

      # A partial runs in the view of each template that renders it.
      # @rbs template: Facts::Template
      # @rbs name: String
      # @rbs seen: Set[String]
      #: (Facts::Template, String, Set[String]) -> [Array[String]?, String?]
      def safe_partial(template, name, seen)
        renderers = template.rendered_by
        return [nil, "a render sigfactory cannot read may run #{template.path}"] if renderers.nil? || renderers.empty?

        owners = [] #: Array[String]
        renderers.sort.each do |renderer|
          return [nil, "#{renderer.delete_prefix("::")} renders #{template.path} from its code"] if renderer.start_with?("::")

          found = @by_path[renderer] or return [nil, "#{renderer} renders #{template.path} and the checker does not read it"]
          inner, reason = safe(found, name, seen)
          return [nil, reason] unless inner

          owners |= inner
        end
        # A render in a helper, or one that gets the name in a value, is no
        # caller in the facts.
        further_places(template).each do |place|
          next if renderers.include?(place.path)

          found = @by_path[place.path] or return [nil, "#{place.path} may render #{template.path}"]
          inner, reason = safe(found, name, seen)
          return [nil, reason] unless inner

          owners |= inner
        end
        [owners, nil]
      end

      # A template that is no partial: its owner's actions render it, at
      # the end of its own action or with `render` by its name.
      # @rbs template: Facts::Template
      # @rbs name: String
      #: (Facts::Template, String) -> [Array[String]?, String?]
      def safe_page(template, name)
        owner = template.owners.first
        return [nil, "#{template.path} runs in the views of several owners"] unless template.owners.size == 1 && owner

        controller = @controllers[owner] or return [nil, "#{owner.delete_prefix("::")} is no controller of the app's"]
        return [nil, "#{template.path} is outside #{VIEWS}"] unless template.path.start_with?(VIEWS)

        full = template.path.delete_prefix(VIEWS).sub(/\.[^\/]*\z/, "")
        action = File.basename(full)
        mailer = mailer?(owner)
        return safe_layout(template, name, layout_users(full, owner)) if full.match?(LAYOUT)
        family = family(owner)
        others = running(template, controller, action, family)
        return [nil, others] if others.is_a?(String)

        @sites.each do |site|
          next unless renders?(site, full, action, family)
          next if [controller, *others].any? { |each| in_action?(site, each.name) }
          next if allowed_outside?(site, name, owner, full, action)
          helper = allowed_helper?(site, name, owner, template, full, action)
          next if helper == true
          return [nil, helper] if helper.is_a?(String)

          place = "#{site.path}:#{site.call.location.start_line}"
          return [nil, "#{place} renders a template the text does not name"] if site.target.kind == :unknown

          return [nil, "#{place} renders #{template.path} outside an action of #{owner.delete_prefix("::")}"]
        end
        far = @sites.find { |site| from_afar?(site, full, action, family) && !allowed_outside?(site, name, owner, full, action) }
        return [nil, "#{far.path}:#{far.call.location.start_line} renders a template the text does not name"] if far

        owners, reason = page_actions(controller, full, action, name, mailer, template.path)
        return [nil, reason] unless owners

        others.each do |each|
          found, reason = page_actions(each, full, action, name, mailer, template.path)
          return [nil, reason] if found.nil? && reason != unrendered(each.name, template.path)

          owners += found.to_a
        end
        [owners, nil]
      end

      # The other controllers that render the owner's page, or the reason one
      # may that the facts do not name. A controller finds a page in its own
      # folder and in those of the classes above it, so one below the owner
      # may render the page and one above it may not, and the booted app says
      # which do for an action of the page's name.
      # @rbs template: Facts::Template
      # @rbs controller: Facts::Controller
      # @rbs action: String
      # @rbs family: Set[String]
      #: (Facts::Template, Facts::Controller, String, Set[String]) -> (Array[Facts::Controller] | String)
      def running(template, controller, action, family)
        owner = controller.name
        near = @controllers.values.select { _1.name != owner && family.include?(_1.name) }.sort_by(&:name)
        listed = template.default_render
        unless listed.include?("#{owner}##{action}")
          first = near.find { _1.actions.include?(action) }
          return "#{first.name.delete_prefix("::")} runs the action #{action} too" if first
        end
        near.select { |each| listed.include?("#{each.name}##{action}") || (!each.actions.include?(action) && @code.descends?(each.name, owner)) }
      end

      # @rbs owner: String
      # @rbs path: String
      #: (String, String) -> String
      def unrendered(owner, path) = "no action of #{owner.delete_prefix("::")} renders #{path}"

      # @rbs controller: Facts::Controller
      # @rbs full: String
      # @rbs action: String
      # @rbs name: String
      # @rbs mailer: bool
      # @rbs path: String
      #: (Facts::Controller, String, String, String, bool, String) -> [Array[String]?, String?]
      def page_actions(controller, full, action, name, mailer, path)
        owner = controller.name
        reached = false
        controller.actions.sort.each do |each|
          found = @code.find(owner, each.to_sym)
          own = each == action
          if found.nil?
            return [nil, "the action #{each} of #{owner.delete_prefix("::")} is written outside the app's code"] if own

            next
          end
          probes = action_sites(found.last, full, action, own, mailer)
          next if probes.empty? && !(own && !mailer)

          reached = true
          reason = written_at(controller, each, found.last, probes, own && !mailer, name)
          return [nil, reason] if reason
        end
        unless controller.actions.include?(action) || mailer || @code.find(owner, action.to_sym)
          # Rails renders a template that has no action of its name too.
          reached = true
          return [nil, "the action #{action}, which only the template makes, can render it before a write"] unless entered?(controller, action, name)
        end
        return [nil, unrendered(owner, path)] unless reached

        [[owner], nil]
      end

      # A layout runs around a page that any controller of its kind renders,
      # when the page's action ends or when a render in it runs, and around
      # a render outside an action, as a callback's or a rescue handler's:
      # any controller may name it (`layout`, `render layout:`), and one that
      # inherits it renders it with no site of its own. So its variable is
      # typed only where every controller that may take the file (layout_users)
      # writes the variable before any action runs (always_entered?), and no render
      # outside an action and a template can run before that.
      # @rbs template: Facts::Template
      # @rbs name: String
      # @rbs users: Array[String]
      #: (Facts::Template, String, Array[String]) -> [Array[String]?, String?]
      def safe_layout(template, name, users)
        @controllers.values_at(*users.sort).compact.each do |controller|
          next if always_entered?(controller, name)

          return [nil, "#{controller.name.delete_prefix("::")} can render #{template.path} as its layout before a callback writes #{name}"]
        end
        outside = @sites.find { |site| !@by_path.key?(site.path) && !(site.owner && in_action?(site, site.owner)) }
        return [nil, "#{outside.path}:#{outside.call.location.start_line} can render #{template.path} as a layout outside an action"] if outside

        [users, nil]
      end

      # The controllers that may take a layout: each of its owner's kind, and
      # each of the other kind where a text of that kind names the file, or
      # names a layout by a value. A mailer and a controller look a layout up
      # in the same folder.
      # @rbs full: String
      # @rbs owner: String
      #: (String, String) -> Array[String]
      def layout_users(full, owner)
        named = @layouts ||= LayoutNames.read(@texts) #: Array[LayoutNames::Found]
        file = LayoutNames.plain(full)
        own = mailer?(owner)
        @controllers.keys.select do |one|
          kind = mailer?(one)
          kind == own || LayoutNames.implied(one) == file || named.any? { |each| (each.name.nil? || each.name == file) && (each.owner.nil? || mailer?(each.owner.to_s) == kind) }
        end
      end

      # Whether every request the controller handles writes the variable
      # before its action runs, whatever the action: its initialize does, or
      # a before_action with no condition, no only:, and no except: does, so
      # an action Rails runs for a template with no def is covered too.
      # @rbs controller: Facts::Controller
      # @rbs name: String
      #: (Facts::Controller, String) -> bool
      def always_entered?(controller, name)
        return true if @ahead&.enters?(controller.name, nil, name)

        verdict = Assigned::Verdict.new(@code, @facts.controllers, controller.name, name.to_sym)
        constructor = @code.find(controller.name, :initialize)
        if constructor
          flow = Assigned::Flow.new(verdict, controller.name, name.to_sym, halts: false)
          return true if flow.run(constructor.last.node.body, false).equal?(true) && !flow.early_return
        end
        return false if controller.actions.any? { @code.bypasses_callbacks?(_1) }

        controller.callbacks.any? do |callback|
          method = callback.method
          next false unless method && !callback.conditional && callback.only.nil? && callback.except.empty?

          verdict.writes?(controller.name, method.to_sym, true)
        end
      end

      # The render sites within one action that can render the template:
      # `render` by its name, or with options alone in its own action,
      # `respond_to` in its own action, and `mail` in a mailer's.
      # @rbs found: Assigned::Def
      # @rbs full: String
      # @rbs action: String
      # @rbs own: bool
      # @rbs mailer: bool
      #: (Assigned::Def, String, String, bool, bool) -> Array[Prism::CallNode]
      def action_sites(found, full, action, own, mailer)
        start = found.node.location.start_offset
        @sites.filter_map do |site|
          next unless site.path == found.path && site.def_node&.location&.start_offset == start

          target = site.target
          call = site.call
          hit = case call.name
                when :mail then own && mailer
                when :respond_to then own && !mailer
                else
                  case target.kind
                  when :default then own
                  when :action then target.name == action
                  when :template then target.name == full
                  when :unknown then true
                  else false
                  end
                end
          call if hit
        end
      end

      # Why a render in the action can come before a write, or nil when
      # every one comes after.
      # @rbs controller: Facts::Controller
      # @rbs action: String
      # @rbs found: Assigned::Def
      # @rbs probes: Array[Prism::CallNode]
      # @rbs ends: bool
      # @rbs name: String
      #: (Facts::Controller, String, Assigned::Def, Array[Prism::CallNode], bool, String) -> String?
      def written_at(controller, action, found, probes, ends, name)
        where = "#{controller.name.delete_prefix("::")}##{action}"
        unknown = probes.find { |call| OutsideRenders::RENDERS.include?(call.name) && ViewVariables.target(call).kind == :unknown }
        return "#{found.path}:#{unknown.location.start_line} renders a template the text does not name" if unknown

        verdict = Assigned::Verdict.new(@code, @facts.controllers, controller.name, name.to_sym)
        flow = Assigned::Flow.new(verdict, controller.name, name.to_sym, halts: true, probes: probes.to_set { _1.location.start_offset })
        last = flow.run(found.node.body, entered?(controller, action, name))
        probes.each do |call|
          next if flow.probed[call.location.start_offset].equal?(true)

          return "#{found.path}:#{call.location.start_line} renders before #{where} writes #{name}"
        end
        return nil unless ends
        return "#{where} can end before it writes #{name}" if last.equal?(false)

        early = flow.returns.find { |node, written| !written && !halting?(node) }
        "#{found.path}:#{early.first.location.start_line} returns before #{where} writes #{name}" if early
      end

      # Whether every way into the action has written the variable: the
      # controller's initialize, or a before_action that runs for it with
      # no condition and writes it on every path that goes on.
      # @rbs controller: Facts::Controller
      # @rbs action: String
      # @rbs name: String
      #: (Facts::Controller, String, String) -> bool
      def entered?(controller, action, name)
        return true if @ahead&.enters?(controller.name, action, name)

        verdict = Assigned::Verdict.new(@code, @facts.controllers, controller.name, name.to_sym)
        constructor = @code.find(controller.name, :initialize)
        if constructor
          flow = Assigned::Flow.new(verdict, controller.name, name.to_sym, halts: false)
          return true if flow.run(constructor.last.node.body, false).equal?(true) && !flow.early_return
        end
        return false if @code.bypasses_callbacks?(action)

        controller.callbacks.any? do |callback|
          method = callback.method
          next false unless method && !callback.conditional
          next false if (only = callback.only) && !only.include?(action)
          next false if callback.except.include?(action)

          verdict.writes?(controller.name, method.to_sym, true)
        end
      end

      # A return whose value ends the request without the action's render.
      # @rbs node: Prism::ReturnNode
      #: (Prism::ReturnNode) -> bool
      def halting?(node)
        value = node.arguments&.arguments&.first
        # Only the library's own call performs or raises; a def of the name
        # in the app may return without either, and Rails then renders the
        # action's template.
        value.is_a?(Prism::CallNode) && value.receiver.nil? && HALTING.include?(value.name) && value.name != :render && !@code.defines?(value.name)
      end

      # Whether a site can render the template: by its full name anywhere,
      # by its bare name or its action's default in the classes that run
      # the template's actions, and any render whose template the text
      # does not name there.
      # @rbs site: Site
      # @rbs full: String
      # @rbs action: String
      # @rbs family: Set[String]
      #: (Site, String, String, Set[String]) -> bool
      def renders?(site, full, action, family)
        target = site.target
        return target.name == full if target.kind == :template
        return false if site.call.name == :mail

        near = site.owner.nil? || family.include?(site.owner) || @code.modules.key?(site.owner)
        return false unless near

        if site.call.name == :respond_to
          # A nearby `respond_to` counts as a render of every page, because
          # an arm can fall through to a template, unless its block is
          # settled and every arm performs without one.
          return !ViewVariables.no_template_respond?(site.call, ->(name) { @code.defines?(name) })
        end

        case target.kind
        when :action then target.name == action
        when :default then true
        when :unknown
          # A helper `render` the text does not name is a render of this
          # page only when a caller passes this template's name. Until
          # that allowlist settles the callers, the unknown target is a
          # render of every nearby page.
          resolved = helper_targets(site)
          return true unless resolved

          resolved.any? { |each| page_target?(each, full, action) }
        else false
        end
      end

      # The targets a helper `render` the text does not name becomes,
      # one per caller, an empty list when no call and no reachable
      # send or method can run the helper, or nil when the callers and their arguments are not all settled.
      # The answer reads the site, the texts, and the templates alone, and
      # finding it walks all of them, while every variable of every page
      # asks: so each site is answered once.
      # @rbs site: Site
      #: (Site) -> Array[Target]?
      def helper_targets(site)
        return nil unless site.call.name == :render && site.target.kind == :unknown

        @helper_targets.fetch(site) { @helper_targets[site] = read_helper_targets(site) }
      end

      # @rbs site: Site
      #: (Site) -> Array[Target]?
      def read_helper_targets(site)
        found = helper_host(site) or return nil
        method, node = found
        return nil unless unique_helper?(method, site)
        return nil if @facts.templates.any? { _1.code.nil? }
        # helper_callers sees a call only when the call's name is the
        # helper. send, public_send, __send__, and method do not carry
        # that name, so a reach through them is not an enumerated caller.
        return nil if helper_opaque_reach?(method) || helper_named_elsewhere?(method)

        callers = helper_callers(method)
        # No call of the name, and no send or method that can reach the
        # helper: the render does not run, so it is no render of this page,
        # whatever the body does with its parameters before it.
        return [] if callers.empty?
        return nil unless forwarded_render?(node, site.call)
        return nil unless callers.all? { |caller| settled_helper_caller?(caller) }

        targets = callers.map { |caller| caller_target(node, site.call, caller.fetch(:call)) }
        return nil if targets.any? { _1.kind == :unknown || _1.kind == :default }

        targets
      end

      # Whether a resolved helper render of this template has the
      # variable written before every caller that names it. True when
      # that holds, a reason when a caller names it and the write is
      # not shown, and nil when this site is not such a helper render.
      # @rbs site: Site
      # @rbs name: String
      # @rbs owner: String
      # @rbs template: Facts::Template
      # @rbs full: String
      # @rbs action: String
      #: (Site, String, String, Facts::Template, String, String) -> (bool | String | nil)
      def allowed_helper?(site, name, owner, template, full, action)
        targets = helper_targets(site) or return nil
        found = helper_host(site) or return nil
        method, node = found
        callers = helper_callers(method)
        callers.zip(targets).each do |caller, target|
          next unless target && page_target?(target, full, action)

          reason = helper_caller_written?(caller, name, owner, template)
          return reason if reason
        end
        true
      end

      # The helper method and its def, when the site sits in a module
      # the texts hold.
      # @rbs site: Site
      #: (Site) -> [Symbol, Prism::DefNode]?
      def helper_host(site)
        node = site.def_node or return nil
        owner = site.owner or return nil
        return nil unless @code.modules.key?(owner)

        found = @code.modules[owner]&.defs&.[](node.name) or return nil
        return nil unless found.path == site.path && found.node.location.start_offset == node.location.start_offset

        [node.name, node]
      end

      # Whether this is the only def of the name in the texts.
      # @rbs method: Symbol
      # @rbs site: Site
      #: (Symbol, Site) -> bool
      def unique_helper?(method, site)
        modules = @code.modules.values.count { _1.defs.key?(method) }
        classes = @code.classes.values.count { _1.defs.key?(method) }
        modules == 1 && classes.zero? && helper_host(site)&.first == method
      end

      # Whether the helper passes its parameters to `render` as the
      # caller passed them: `render(*args)` of a rest parameter,
      # `render(name)` of a parameter, or `render` with `template:` or
      # `action:` of a parameter.
      # @rbs node: Prism::DefNode
      # @rbs call: Prism::CallNode
      #: (Prism::DefNode, Prism::CallNode) -> bool
      def forwarded_render?(node, call)
        arguments = call.arguments&.arguments || []
        return false unless arguments.size == 1

        first = arguments.fetch(0)
        # The caller's first argument is the one render gets only where
        # the def hands on its first positional parameter, or a rest
        # parameter with nothing before it, and nothing in the body can
        # give that local another value first.
        names = helper_param_names(node).first(1)
        rest = names.empty? && helper_param_names(node, all: true).empty? ? helper_rest_name(node) : nil
        if first.is_a?(Prism::SplatNode)
          read = first.expression
          return read.is_a?(Prism::LocalVariableReadNode) && rest == read.name && helper_param_kept?(node, read)
        end
        if first.is_a?(Prism::LocalVariableReadNode)
          return names.include?(first.name) && helper_param_kept?(node, first)
        end
        return false unless first.is_a?(Prism::KeywordHashNode) || first.is_a?(Prism::HashNode)

        keys = first.elements
        return false unless keys.size == 1

        assoc = keys.first
        return false unless assoc.is_a?(Prism::AssocNode) && assoc.key.is_a?(Prism::SymbolNode)
        return false unless %w[template action].include?(assoc.key.unescaped)

        value = assoc.value
        value.is_a?(Prism::LocalVariableReadNode) && names.include?(value.name) && helper_param_kept?(node, value)
      end

      # Whether the body of the def leaves the parameter as the caller
      # passed it: the render call reads the local and nothing else does,
      # so no call can change the value in place (an index write on the
      # rest array, a `<<`, a bang method, or a method it is passed to);
      # no write of the local, no block or lambda parameter that shadows
      # it, no `super` that hands it on implicitly, and no binding or eval
      # that could reach it. An allowlist of the one read, since the ways
      # to change an object in place cannot be listed.
      # @rbs node: Prism::DefNode
      # @rbs read: Prism::LocalVariableReadNode
      #: (Prism::DefNode, Prism::LocalVariableReadNode) -> bool
      def helper_param_kept?(node, read)
        name = read.name
        pending = [node.body].compact #: Array[Prism::Node]
        until pending.empty?
          child = pending.pop or break
          pending.concat(child.compact_child_nodes)
          return false if child.is_a?(Prism::CallNode) && %i[binding eval local_variable_set].include?(child.name)
          return false if child.is_a?(Prism::ForwardingSuperNode)
          case child
          when Prism::LocalVariableReadNode
            return false if child.name == name && child.location.start_offset != read.location.start_offset
          when Prism::LocalVariableWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOrWriteNode,
               Prism::LocalVariableTargetNode, Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode,
               Prism::OptionalKeywordParameterNode, Prism::RestParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode,
               Prism::BlockLocalVariableNode
            return false if child.name == name
          end
        end
        true
      end

      # The names of the def's positional parameters before any rest
      # parameter, or with all, every positional one.
      # @rbs node: Prism::DefNode
      # @rbs all: bool
      #: (Prism::DefNode, ?all: bool) -> Array[Symbol]
      def helper_param_names(node, all: false)
        params = node.parameters
        return [] unless params.is_a?(Prism::ParametersNode)

        names = [] #: Array[Symbol]
        posts = all ? params.posts : [] #: Array[Prism::Node]
        [*params.requireds, *params.optionals, *posts].each do |param|
          case param
          when Prism::RequiredParameterNode, Prism::OptionalParameterNode
            names << param.name
          end
        end
        names
      end

      # @rbs node: Prism::DefNode
      #: (Prism::DefNode) -> Symbol?
      def helper_rest_name(node)
        params = node.parameters
        return nil unless params.is_a?(Prism::ParametersNode)

        rest = params.rest
        rest.name if rest.is_a?(Prism::RestParameterNode)
      end

      # Every call of the helper in the texts and in the templates.
      # @rbs method: Symbol
      #: (Symbol) -> Array[{ path: String, def_node: Prism::DefNode?, call: Prism::CallNode, owner: String?, module: bool }]
      def helper_callers(method) = @helper_callers[method] ||= read_helper_callers(method)

      # @rbs method: Symbol
      #: (Symbol) -> Array[{ path: String, def_node: Prism::DefNode?, call: Prism::CallNode, owner: String?, module: bool }]
      def read_helper_callers(method)
        from_texts = @texts.sort.flat_map { |path, text| calls_in(path, Trees.parse(text).value, nil, nil, false, method) }
        from_templates = @templates.sort_by(&:path).flat_map do |template|
          calls_in(template.path, Trees.parse(template.code.to_s).value, nil, nil, false, method)
        end
        from_texts + from_templates
      end

      # Whether the call is one this decision can read: on self, with
      # no splat, in a template or in a def the texts hold.
      # @rbs caller: { path: String, def_node: Prism::DefNode?, call: Prism::CallNode, owner: String?, module: bool }
      #: ({ path: String, def_node: Prism::DefNode?, call: Prism::CallNode, owner: String?, module: bool }) -> bool
      def settled_helper_caller?(caller)
        call = caller.fetch(:call)
        return false unless call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode)

        arguments = call.arguments&.arguments || []
        return false if arguments.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

        path = caller.fetch(:path)
        return true if @by_path.key?(path)

        node = caller.fetch(:def_node) or return false
        owner = caller.fetch(:owner) or return false
        if caller.fetch(:module)
          found = @code.modules[owner]&.defs&.[](node.name)
        else
          found = @code.classes[owner]&.defs&.[](node.name)
        end
        !found.nil? && found.path == path && found.node.location.start_offset == node.location.start_offset
      end

      # The target the helper `render` has for this caller.
      # @rbs node: Prism::DefNode
      # @rbs render: Prism::CallNode
      # @rbs caller: Prism::CallNode
      #: (Prism::DefNode, Prism::CallNode, Prism::CallNode) -> Target
      def caller_target(node, render, caller)
        arguments = render.arguments&.arguments || []
        first = arguments.fetch(0)
        passed = caller.arguments&.arguments || []
        if first.is_a?(Prism::SplatNode)
          return ViewVariables.target_of(passed)
        end

        ViewVariables.target_of(passed.first(1))
      end

      # Whether a target names this page.
      # @rbs target: Target
      # @rbs full: String
      # @rbs action: String
      #: (Target, String, String) -> bool
      def page_target?(target, full, action)
        case target.kind
        when :template then target.name == full
        when :action then target.name == action
        when :default, :unknown then true
        else false
        end
      end

      # Why a caller that names this template can render it before a
      # write, or nil when the write is shown first.
      # @rbs caller: { path: String, def_node: Prism::DefNode?, call: Prism::CallNode, owner: String?, module: bool }
      # @rbs name: String
      # @rbs owner: String
      # @rbs template: Facts::Template
      #: ({ path: String, def_node: Prism::DefNode?, call: Prism::CallNode, owner: String?, module: bool }, String, String, Facts::Template) -> String?
      def helper_caller_written?(caller, name, owner, template)
        path = caller.fetch(:path)
        call = caller.fetch(:call)
        place = "#{path}:#{call.location.start_line}"
        if (calling = @by_path[path])
          # The helper runs while that template runs. The same page is
          # already held to a write before its own action renders it.
          return nil if calling.path == template.path

          found, = safe(calling, name)
          return "#{place} renders #{template.path} outside an action of #{owner.delete_prefix("::")}" unless found

          return nil
        end

        node = caller.fetch(:def_node)
        host_owner = caller.fetch(:owner)
        return "#{place} renders #{template.path} outside an action of #{owner.delete_prefix("::")}" unless node && host_owner
        return "#{place} renders #{template.path} outside an action of #{owner.delete_prefix("::")}" if caller.fetch(:module)
        return "#{place} renders #{template.path} outside an action of #{owner.delete_prefix("::")}" unless family(owner).include?(host_owner)

        # The family is read from the texts, and a class of that family
        # need not be a controller the facts hold, so the lookup can miss.
        return "#{place} renders #{template.path} outside an action of #{owner.delete_prefix("::")}" unless @controllers.key?(host_owner)

        host = @controllers.fetch(host_owner)
        return "#{place} renders #{template.path} outside an action of #{owner.delete_prefix("::")}" unless host.actions.include?(node.name.to_s)

        written = probed_written?(host, node.name.to_s, node, call, entered?(host, node.name.to_s, name), name)
        return nil if written

        "#{place} renders before #{host.name.delete_prefix("::")}##{node.name} writes #{name}"
      end

      # Whether a site is in the body of an action the owner runs, which
      # the owner's actions are read for.
      # @rbs site: Site
      # @rbs owner: String
      #: (Site, String) -> bool
      def in_action?(site, owner)
        node = site.def_node or return false
        @actions.fetch(owner, Set.new).include?([site.path, node.location.start_offset])
      end

      # Whether a named-template render outside an action is one to
      # type: every call of the name anywhere in the texts
      # is a call in a def of a class in the chain, that def is an
      # action or an unconditional symbol callback, and Assigned's
      # flow shows the variable written before that call, or before
      # the render when Rails itself calls the method as a callback.
      # A call in a class-body block, a module def, a lambda, or
      # another class stays untyped.
      # @rbs site: Site
      # @rbs name: String
      # @rbs owner: String
      # @rbs full: String
      # @rbs action: String
      #: (Site, String, String, String, String) -> bool
      def allowed_outside?(site, name, owner, full, action)
        return false unless named_render_of?(site, full, action)

        host = host_method(site) or return false
        klass, method, found = host
        return false if method == :initialize
        # An action of a descendant is still an action, but of a class
        # that does not own the template; that shape stays untyped.
        return false if family_action?(method, found)
        # A subclass that defines the same name can take the call, and
        # that body is another site.
        return false if family(klass).any? { |other| other != klass && @code.classes[other]&.defs&.key?(method) }

        callers = callers_of(method)
        callbacks = callback_hosts(method)
        return false if callers.empty? && callbacks.empty?
        return false if opaque_reach?(method)
        return false unless symbols_accounted?(method)
        # A public method that is no callback can be an action Rails
        # routes, or a call from outside the texts.
        return false if found.visibility == :public && callbacks.empty?
        # Every call of the name has to sit in a def of a class in the
        # chain. A class-body block, a module def, a lambda, or another
        # class can run before the write.
        return false unless callers.all? { |caller| enumerated_caller?(caller, klass) }

        return false unless callbacks.all? { |controller, callback| callback_render_written?(controller, callback, found, site, name) }
        callers.all? { |caller| caller_written?(caller, name) }
      end

      # Whether the site is a `render` of this template by its bare or
      # full name.
      # @rbs site: Site
      # @rbs full: String
      # @rbs action: String
      #: (Site, String, String) -> bool
      def named_render_of?(site, full, action)
        return false unless site.call.name == :render

        target = site.target
        (target.kind == :action && target.name == action) || (target.kind == :template && target.name == full)
      end

      # The class, name, and def the site is written in, when the texts
      # hold that def as an instance method.
      # @rbs site: Site
      #: (Site) -> [String, Symbol, Assigned::Def]?
      def host_method(site)
        node = site.def_node or return nil
        owner = site.owner or return nil
        found = @code.classes[owner]&.defs&.[](node.name) or return nil
        return nil unless found.path == site.path && found.node.location.start_offset == node.location.start_offset

        [owner, node.name, found]
      end

      # Whether a family controller runs this def as an action.
      # @rbs method: Symbol
      # @rbs found: Assigned::Def
      #: (Symbol, Assigned::Def) -> bool
      def family_action?(method, found)
        place = Facts::Place.new(path: found.path, line: found.node.location.start_line)
        @controllers.each_value.any? do |controller|
          controller.actions.include?(method.to_s) && controller.defined[method.to_s] == place
        end
      end

      # Every call of the name in the texts, with the class or module
      # and the instance def that hold it when the text shows those.
      # @rbs method: Symbol
      #: (Symbol) -> Array[{ path: String, def_node: Prism::DefNode?, call: Prism::CallNode, owner: String?, module: bool }]
      def callers_of(method)
        @texts.sort.flat_map { |path, text| calls_in(path, Trees.parse(text).value, nil, nil, false, method) }
      end

      # Walk a tree for calls of the name, keeping the instance def and
      # whether that def sits in a module.
      # @rbs path: String
      # @rbs node: Prism::Node
      # @rbs owner: String?
      # @rbs def_node: Prism::DefNode?
      # @rbs in_module: bool
      # @rbs method: Symbol
      # @rbs nesting: Array[String]
      #: (String, Prism::Node, String?, Prism::DefNode?, bool, Symbol, ?Array[String]) -> Array[{ path: String, def_node: Prism::DefNode?, call: Prism::CallNode, owner: String?, module: bool }]
      def calls_in(path, node, owner, def_node, in_module, method, nesting = [])
        case node
        when Prism::ClassNode
          written = node.constant_path.slice
          name = written.start_with?("::") ? written : "#{nesting.last}::#{written}"
          return node.compact_child_nodes.flat_map { calls_in(path, _1, name, nil, false, method, [*nesting, name]) }
        when Prism::ModuleNode
          written = node.constant_path.slice
          name = written.start_with?("::") ? written : "#{nesting.last}::#{written}"
          return node.compact_child_nodes.flat_map { calls_in(path, _1, name, nil, true, method, [*nesting, name]) }
        when Prism::DefNode
          inner = node.receiver ? nil : node
          return node.compact_child_nodes.flat_map { calls_in(path, _1, owner, inner, in_module, method, nesting) }
        when Prism::CallNode
          found = [] #: Array[{ path: String, def_node: Prism::DefNode?, call: Prism::CallNode, owner: String?, module: bool }]
          found << { path:, def_node:, call: node, owner:, module: in_module } if node.name == method
          return found + node.compact_child_nodes.flat_map { calls_in(path, _1, owner, def_node, in_module, method, nesting) }
        end
        node.compact_child_nodes.flat_map { calls_in(path, _1, owner, def_node, in_module, method, nesting) }
      end

      # Whether the call is on self, in an instance def of a class in
      # the chain.
      # @rbs caller: { path: String, def_node: Prism::DefNode?, call: Prism::CallNode, owner: String?, module: bool }
      # @rbs klass: String
      #: ({ path: String, def_node: Prism::DefNode?, call: Prism::CallNode, owner: String?, module: bool }, String) -> bool
      def enumerated_caller?(caller, klass)
        return false if caller.fetch(:module)
        node = caller.fetch(:def_node) or return false
        owner = caller.fetch(:owner) or return false
        return false unless family(klass).include?(owner)

        call = caller.fetch(:call)
        return false unless call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode)

        found = @code.classes[owner]&.defs&.[](node.name)
        !found.nil? && found.path == caller.fetch(:path) && found.node.location.start_offset == node.location.start_offset
      end

      # Controllers whose callbacks name the method, with that callback.
      # @rbs method: Symbol
      #: (Symbol) -> Array[[Facts::Controller, Facts::ActionCallback]]
      def callback_hosts(method)
        @controllers.each_value.flat_map do |controller|
          controller.callbacks.filter_map do |callback|
            [controller, callback] if callback.method == method.to_s
          end
        end
      end

      # Whether a send, a method object, or a call of the name can
      # reach a controller or mailer method. A send in a controller or
      # a mailer can. A send on a controller or mailer constant from
      # anywhere can. A send on a model, or on a helper's other
      # receiver, cannot.
      # @rbs method: Symbol
      #: (Symbol) -> bool
      def opaque_reach?(method)
        names = controller_names
        @texts.any? do |path, text|
          if controller_path?(path)
            opaque_in?(text, method)
          else
            opaque_controller_receiver?(text, method, names)
          end
        end
      end

      # Whether this path is a controller or a mailer, whose self can
      # call the method.
      # @rbs path: String
      #: (String) -> bool
      def controller_path?(path)
        path.start_with?("app/controllers/", "app/mailers/")
      end

      # The controller and mailer names a send's receiver can name.
      # @rbs return: Set[String]
      #: () -> Set[String]
      def controller_names
        @facts.controllers.map { _1.name.delete_prefix("::") }.to_set
      end

      # Whether a send or a method object in this text names a
      # controller or mailer constant as its receiver, and can call
      # the method.
      # @rbs text: String
      # @rbs method: Symbol
      # @rbs names: Set[String]
      #: (String, Symbol, Set[String]) -> bool
      def opaque_controller_receiver?(text, method, names)
        pending = [Trees.parse(text).value] #: Array[Prism::Node]
        until pending.empty?
          child = pending.pop or break
          pending.concat(child.compact_child_nodes)
          next unless child.is_a?(Prism::CallNode)
          next unless ClosedWorld::SENDS.include?(child.name) || ClosedWorld::METHOD_OBJECTS.include?(child.name)
          next unless controller_constant?(child.receiver, names)

          first = child.arguments&.arguments&.first
          return true unless first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
          return true if first.unescaped == method.to_s
        end
        false
      end

      # Whether the receiver is a controller or mailer constant.
      # @rbs receiver: Prism::Node?
      # @rbs names: Set[String]
      #: (Prism::Node?, Set[String]) -> bool
      def controller_constant?(receiver, names)
        written = case receiver
                  when Prism::ConstantReadNode, Prism::ConstantPathNode then receiver.slice.delete_prefix("::")
                  end
        return false unless written

        names.include?(written) || names.any? { _1.end_with?("::#{written}") }
      end

      # Whether a controller, a helper, or a template can reach the
      # helper through send, public_send, __send__, or method on self
      # or with no receiver. A send on a receiver that cannot be the
      # view is no call of the helper. A send whose name is not a
      # literal can name the helper too.
      # @rbs method: Symbol
      #: (Symbol) -> bool
      def helper_opaque_reach?(method)
        @texts.any? { |path, text| helper_view_path?(path) && opaque_in?(text, method, view_send: true) } ||
          @templates.any? { |template| opaque_in?(template.code.to_s, method, view_send: true) }
      end

      # Whether any text or template names the helper other than by
      # calling it: an alias, alias_method, delegate, or any symbol or
      # string of the name can hand the helper on under a name the
      # caller walk does not count, so the callers are not all shown.
      # @rbs method: Symbol
      #: (Symbol) -> bool
      def helper_named_elsewhere?(method)
        [*@texts.values, *@templates.map { _1.code.to_s }].any? do |text|
          pending = [Trees.parse(text).value] #: Array[Prism::Node]
          found = false
          until pending.empty? || found
            child = pending.pop or break
            pending.concat(child.compact_child_nodes)
            found = (child.is_a?(Prism::SymbolNode) || child.is_a?(Prism::StringNode)) && child.unescaped == method.to_s
          end
          found
        end
      end

      # Whether this path is a controller or a helper, whose self in a
      # view or an action can be the view that calls the helper.
      # @rbs path: String
      #: (String) -> bool
      def helper_view_path?(path)
        path.start_with?("app/controllers/", "app/helpers/")
      end

      # Whether this text can reach the method through send,
      # public_send, __send__, or method. view_send counts only a send
      # on self or with no receiver, which is the send that can be a
      # call of a helper on the view.
      # @rbs text: String
      # @rbs method: Symbol
      # @rbs view_send: bool
      #: (String, Symbol, ?view_send: bool) -> bool
      def opaque_in?(text, method, view_send: false)
        pending = [Trees.parse(text).value] #: Array[Prism::Node]
        until pending.empty?
          child = pending.pop or break
          pending.concat(child.compact_child_nodes)
          next unless child.is_a?(Prism::CallNode)
          next if view_send && !(child.receiver.nil? || child.receiver.is_a?(Prism::SelfNode))

          if ClosedWorld::SENDS.include?(child.name) || ClosedWorld::METHOD_OBJECTS.include?(child.name)
            first = child.arguments&.arguments&.first
            return true unless first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
            return true if first.unescaped == method.to_s
          end
        end
        false
      end

      # Whether every symbol of the name is a visibility or callback
      # macro argument: any other symbol can hand the name to Rails or
      # to `send`.
      # @rbs method: Symbol
      #: (Symbol) -> bool
      def symbols_accounted?(method)
        named = 0
        argued = 0
        @texts.each_value do |text|
          pending = [Trees.parse(text).value] #: Array[Prism::Node]
          until pending.empty?
            child = pending.pop or break
            named += 1 if child.is_a?(Prism::SymbolNode) && child.unescaped == method.to_s
            if child.is_a?(Prism::CallNode) && (CALLBACK_MACROS.include?(child.name) || VISIBILITY.include?(child.name))
              child.arguments&.arguments&.each do |argument|
                argued += 1 if argument.is_a?(Prism::SymbolNode) && argument.unescaped == method.to_s
              end
            end
            pending.concat(child.compact_child_nodes)
          end
        end
        named == argued
      end

      # Whether the call sits in an action or a callback, and Assigned's
      # flow shows the variable written before it on every path.
      # @rbs caller: { path: String, def_node: Prism::DefNode?, call: Prism::CallNode, owner: String?, module: bool }
      # @rbs name: String
      #: ({ path: String, def_node: Prism::DefNode?, call: Prism::CallNode, owner: String?, module: bool }, String) -> bool
      def caller_written?(caller, name)
        node = caller.fetch(:def_node) or return false
        host = family_controllers.find do |controller|
          controller.defined[node.name.to_s] == Facts::Place.new(path: caller.fetch(:path), line: node.location.start_line)
        end
        return false unless host

        method = node.name
        if host.actions.include?(method.to_s)
          return probed_written?(host, method.to_s, node, caller.fetch(:call), entered?(host, method.to_s, name), name)
        end

        callbacks = host.callbacks.select { _1.method == method.to_s }
        return false if callbacks.empty? || callbacks.any?(&:conditional)

        host.actions.all? do |each|
          next true unless callbacks.any? { |callback| callback_applies?(callback, each) }

          start = written_before_callback?(host, method.to_s, each, name)
          probed_written?(host, method.to_s, node, caller.fetch(:call), start, name)
        end
      end

      # Whether a callback that holds the render writes the variable
      # before that render, for every action the callback runs for.
      # @rbs controller: Facts::Controller
      # @rbs callback: Facts::ActionCallback
      # @rbs found: Assigned::Def
      # @rbs site: Site
      # @rbs name: String
      #: (Facts::Controller, Facts::ActionCallback, Assigned::Def, Site, String) -> bool
      def callback_render_written?(controller, callback, found, site, name)
        return false if callback.conditional
        method = callback.method or return false

        controller.actions.all? do |each|
          next true unless callback_applies?(callback, each)

          start = written_before_callback?(controller, method, each, name)
          probed_written?(controller, method, found.node, site.call, start, name)
        end
      end

      # @rbs callback: Facts::ActionCallback
      # @rbs action: String
      #: (Facts::ActionCallback, String) -> bool
      def callback_applies?(callback, action)
        return false if (only = callback.only) && !only.include?(action)
        return false if callback.except.include?(action)

        true
      end

      # Whether initialize or an earlier unconditional callback has
      # written the variable before this callback runs.
      # @rbs controller: Facts::Controller
      # @rbs method: String
      # @rbs action: String
      # @rbs name: String
      #: (Facts::Controller, String, String, String) -> bool
      def written_before_callback?(controller, method, action, name)
        verdict = Assigned::Verdict.new(@code, @facts.controllers, controller.name, name.to_sym)
        constructor = @code.find(controller.name, :initialize)
        if constructor
          flow = Assigned::Flow.new(verdict, controller.name, name.to_sym, halts: false)
          return true if flow.run(constructor.last.node.body, false).equal?(true) && !flow.early_return
        end
        # Stop at this callback: a later one has not run yet. take_while
        # keeps the value of the walk an Array, which a bare break would not.
        controller.callbacks.take_while { |callback| callback.method != method }.each do |callback|
          called = callback.method
          next unless called && !callback.conditional && callback_applies?(callback, action)

          return true if verdict.writes?(controller.name, called.to_sym, true)
        end
        false
      end

      # Whether Assigned's flow of the def finds the variable written at
      # the call.
      # @rbs controller: Facts::Controller
      # @rbs action: String
      # @rbs node: Prism::DefNode
      # @rbs call: Prism::CallNode
      # @rbs start: bool
      # @rbs name: String
      #: (Facts::Controller, String, Prism::DefNode, Prism::CallNode, bool, String) -> bool
      def probed_written?(controller, action, node, call, start, name)
        verdict = Assigned::Verdict.new(@code, @facts.controllers, controller.name, name.to_sym)
        flow = Assigned::Flow.new(verdict, controller.name, name.to_sym, halts: true, probes: Set[call.location.start_offset])
        flow.run(node.body, start)
        flow.probed[call.location.start_offset].equal?(true)
      end

      #: () -> Array[Facts::Controller]
      def family_controllers
        @controllers.values
      end


      # The class and the classes the texts derive from it or it derives
      # from, all of which run the class's actions or its callbacks.
      # @rbs owner: String
      #: (String) -> Set[String]
      def family(owner)
        [*@code.chain(owner), *@code.family(owner)].to_set
      end

      # Whether the owner is a mailer: Action Mailer renders at `mail`.
      # @rbs owner: String
      #: (String) -> bool
      def mailer?(owner)
        name = owner.delete_prefix("::")
        seen = Set.new #: Set[String]
        loop do
          return true if name == "ActionMailer::Base"
          return false unless seen.add?(name)

          above = @facts.namespace(name)&.superclass or return false
          name = above.delete_prefix("::")
        end
      end

      # The row decided for the variable on the owner or the nearest class
      # above it that has one: the topmost class that writes a variable
      # holds the family's one type.
      # @rbs owner: String
      # @rbs name: String
      #: (String, String) -> Results::Variable?
      def row(owner, name)
        @code.chain(owner).each do |klass|
          found = @rows[[klass, name]]
          return found if found
        end
        nil
      end

      # The type of the values the row's class and the classes below it
      # write. The row adds nil where a method may read the variable before
      # any write, but every render a template runs in comes after a write,
      # so nil stays only where a written value can be nil.
      # @rbs row: Results::Variable
      # @rbs type: String
      #: (Results::Variable, String) -> String
      def written(row, type)
        writes = @writes.fetch(row.name, []).select { _1.owner && @code.chain(_1.owner.to_s).include?(row.owner) }
        return type if writes.empty?

        nilable = writes.any? { |write| Results.arms(write.type).any? { _1 == "nil" || _1.end_with?("?") } }
        arms = Results.arms(type)
        arms -= ["nil"] unless nilable
        Results.union(arms)
      end
      
# Whether a template is a partial: its file name starts with an
      # underscore.
      # @rbs template: Facts::Template
      #: (Facts::Template) -> bool
      def partial?(template) = File.basename(template.path).start_with?("_")

      # Whether a `render` in a template names a template, not a partial.
      # @rbs call: Prism::CallNode
      #: (Prism::CallNode) -> bool
      def template_call?(call)
        first = call.arguments&.arguments&.first
        return false unless first.is_a?(Prism::KeywordHashNode) || first.is_a?(Prism::HashNode)

        first.elements.any? { _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::SymbolNode) && %i[template action].include?(Literal.symbol(_1.key.unescaped)) }
      end

      # Every call on self of render, respond_to, or mail in a tree, with
      # the class and the def it is written in.
      # @rbs path: String
      # @rbs node: Prism::Node
      # @rbs owner: String?
      # @rbs def_node: Prism::DefNode?
      # @rbs nesting: Array[String]
      #: (String, Prism::Node, String?, Prism::DefNode?, ?Array[String]) -> Array[Site]
      def sites(path, node, owner, def_node, nesting = [])
        case node
        when Prism::ClassNode, Prism::ModuleNode
          written = node.constant_path.slice
          name = written.start_with?("::") ? written : "#{nesting.last}::#{written}"
          inner = [*nesting, name]
          return node.compact_child_nodes.flat_map { sites(path, _1, name, nil, inner) }
        when Prism::DefNode
          return node.compact_child_nodes.flat_map { sites(path, _1, owner, node.receiver ? nil : node, nesting) }
        when Prism::CallNode
          found = [] #: Array[Site]
          if (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)) && SELF_RENDERS.include?(node.name)
            target = if OutsideRenders::RENDERS.include?(node.name) then ViewVariables.target(node)
                     elsif DEFAULTS.include?(node.name) then Target.new(kind: :default, name: nil)
                     else Target.new(kind: :other, name: nil)
                     end
            found << Site.new(call: node, path:, owner:, def_node:, target:)
          end
          return found + node.compact_child_nodes.flat_map { sites(path, _1, owner, def_node, nesting) }
        end
        node.compact_child_nodes.flat_map { sites(path, _1, owner, def_node, nesting) }
      end
    end
  end
end
