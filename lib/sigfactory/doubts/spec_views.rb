# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../closed_world"
require_relative "../redefined"
require_relative "../trees"

module Sigfactory
  # The specs whose view renders no template. `assign(:story, story)` in the
  # spec of a helper writes on the view that the spec holds, and the
  # helper's methods read it there. A page reads such a value only where the
  # spec makes the view render, so the variables of the pages keep the types
  # their controllers give where no way there is left open. It lists what is
  # known to render nothing, and any other form counts as a render. It is
  # pure: the texts and their definitions (Redefined) in, the paths out. It
  # knows Prism and nothing of files or the booted app.
  class SpecViews
    TESTS = %r{\A(?:spec|test)/} #: Regexp
    # A file whose code runs in no example of another one, unless it shares
    # what it holds.
    EXAMPLES = /_(?:spec|test)\.rb\z/ #: Regexp
    SHARES = /\bshared_|\b(?:include_context|include_examples|it_behaves_like|it_should_behave_like|configure)\b|^\s*module\s/ #: Regexp
    # The calls that give the view of a spec.
    VIEWS = %i[helper view _view].to_set.freeze #: Set[Symbol]
    # What a test calls a stub on. The method it names runs all the same where
    # the stub says so.
    STUBS = %i[allow expect].to_set.freeze #: Set[Symbol]
    # What such a call is given to stand for a method. Any other matcher may
    # call one: `be_shown` runs `shown?`, and an own one what its block says.
    DOUBLES = %i[receive receive_messages receive_message_chain have_received].to_set.freeze #: Set[Symbol]
    # The classes of Rails that a test inherits from. One of another file may
    # have a setup, or tests, that render.
    PARENTS = /\A(?:::)?(?:ActionController|ActionDispatch|ActionMailer|ActionView|ActiveJob|ActiveSupport)::(?:TestCase|IntegrationTest|SystemTestCase)\z/ #: Regexp
    # The variable in which Action View's test keeps the view.
    HELD = "@_view" #: String
    RUNS_ON = /\band_(?:call|wrap)_original\b/ #: Regexp
    # The names of what runs a template, and what may run any method of self.
    RENDER = /\Arender(?:_in|_template|_to_string|_to_body)?\z/ #: Regexp
    OPENS = %i[eval instance_eval instance_exec class_eval class_exec module_eval module_exec binding view_context view_renderer lookup_context
               define_method define_singleton_method singleton_class].to_set.freeze #: Set[Symbol]
    # The methods of Ruby, Active Support, and Action View that render
    # nothing. One with a builder of its own (form_with) or that asks its
    # argument for a page (render_in) is not here.
    PLAIN = %i[
      link_to link_to_if link_to_unless link_to_unless_current button_to mail_to sms_to phone_to current_page? url_for content_tag tag token_list class_names
      concat capture safe_concat content_for content_for? provide safe_join raw sanitize sanitize_css strip_tags strip_links html_escape h j escape_javascript
      simple_format truncate pluralize excerpt highlight word_wrap cycle reset_cycle current_cycle number_to_currency number_to_human number_to_human_size
      number_to_percentage number_to_phone number_with_delimiter number_with_precision time_ago_in_words distance_of_time_in_words
      distance_of_time_in_words_to_now time_tag image_tag image_path image_url asset_path asset_url stylesheet_link_tag javascript_include_tag translate t
      localize l dom_id dom_class params request controller controller_name controller_path action_name flash session cookies logger
      raise fail format sprintf puts p warn rand lambda proc loop block_given? Integer Float String Array Hash Rational freeze nil? class is_a? kind_of?
      respond_to? catch throw require private public protected module_function include extend attr_reader
    ].to_set.freeze #: Set[Symbol]
    ROUTE = /_(?:path|url)\z/ #: Regexp
    # What Ruby or Rails calls on a view by itself.
    HOOKS = %i[method_missing respond_to_missing? default_url_options output_buffer].to_set.freeze #: Set[Symbol]

    # Whether a test of the texts names a variable of its view.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> bool
    def self.assigns?(texts) = texts.any? { |path, text| path.match?(TESTS) && text.scrub.match?(/\bassign\b/) }

    # The paths of the tests that name one on a view that renders nothing.
    # @rbs texts: Hash[String, String]
    # @rbs definitions: Array[Redefined::Definition]
    # @rbs theirs: Set[String] -- the names of the classes and modules of libraries
    # @rbs &on_view: (String) -> bool -- whether a view may have the class or module in it
    #: (Hash[String, String], Array[Redefined::Definition], ?theirs: Set[String]) { (String) -> bool } -> Set[String]
    def self.still(texts, definitions, theirs: Set.new, &on_view) = new(texts, definitions, theirs, &on_view).still

    # @rbs @texts: Hash[String, String]
    # @rbs @made: Hash[Symbol, Array[Redefined::Definition]]
    # @rbs @patterns: Array[Regexp] -- the forms of names that a text computes for one
    # @rbs @any: bool -- whether a method of any name may be put on a view
    # @rbs @elsewhere: Hash[Symbol, Array[Redefined::Definition]] -- what a test may have from a module that no view has
    # @rbs @quiet: Set[Symbol]
    # @rbs @defs: Hash[String, Hash[Integer, Prism::DefNode]]

    # @rbs texts: Hash[String, String]
    # @rbs definitions: Array[Redefined::Definition]
    # @rbs theirs: Set[String]
    # @rbs &on_view: (String) -> bool
    #: (Hash[String, String], Array[Redefined::Definition], Set[String]) { (String) -> bool } -> void
    def initialize(texts, definitions, theirs, &on_view)
      @texts = texts
      on = definitions.select { |one| (owners = one.owners).nil? || owners.empty? || owners.any? { !_1.match?(/\A[\w:]+\z/) || on_view.call(_1) } }
      # One that names neither the method nor the class is under the premise on
      # methods replaced by a name that no text gives. The defs of a module of
      # the app stand for a prepend of it.
      open = on.select { |one| one.names.nil? && one.owners&.any? { _1.match?(/\A[\w:]+\z/) } }
      own = open.empty? ? Set.new : modules(theirs) #: Set[String]
      ahead, open = open.partition { |one| Redefined.told_apart?(one, own, Trees.of(texts.fetch(one.path)).value) }
      @any = open.any?
      last = ahead.map { _1.label.split("::").last.to_s.split.last.to_s }
      on |= definitions.select { |one| one.owners&.any? { last.include?(_1.split("::").last) } }
      @patterns = on.flat_map { |one| (one.names || []).grep(Regexp) }
      @made = Hash.new([]) #: Hash[Symbol, Array[Redefined::Definition]]
      on.each { |one| (one.names || []).grep(String).each { |name| @made[name.to_sym] += [one] } }
      mixed = modules(Set.new)
      @elsewhere = Hash.new([]) #: Hash[Symbol, Array[Redefined::Definition]]
      definitions.each do |one|
        next if one.owners&.none? { mixed.include?(_1.split("::").last.to_s) || mixed.include?(_1.delete_prefix("::")) }

        (one.names || []).grep(String).each { |name| @elsewhere[name.to_sym] += [one] }
      end
      @quiet = Set.new
      @defs = {}
    end

    #: () -> Set[String]
    def still
      none = Set.new #: Set[String]
      tests = @texts.select { |path, _| path.match?(TESTS) }
      # What a file shares may run in the examples of any other one.
      return none if @any || !tests.all? { |path, text| (path.match?(EXAMPLES) && !text.scrub.match?(SHARES)) || quiet_test?(text) }
      # A method that renders nothing may call one of these.
      return none unless (HOOKS | PLAIN).all? { !given?(_1) || quiet?(_1) }

      tests.select { |_, text| text.scrub.match?(/\bassign\b/) && !inherits?(text) && quiet_test?(text) }.keys.to_set
    end

    private

    # The modules that the texts alone define.
    # @rbs theirs: Set[String]
    #: (Set[String]) -> Set[String]
    def modules(theirs)
      found = [Set.new, Set.new] #: [Set[String], Set[String]]
      @texts.each_value { Redefined.modules_in(Trees.of(_1).value, nil, found) }
      found[0].reject { |name| theirs.include?(name) || found[1].include?(name.split("::").last.to_s) }.to_set
    end

    # Whether the app may give a view a method of the name.
    # @rbs name: Symbol
    #: (Symbol) -> bool
    def given?(name) = @made.key?(name) || @patterns.any? { _1.match?(name) }

    # The defs of a text by their places.
    # @rbs path: String
    #: (String) -> Hash[Integer, Prism::DefNode]
    def defs(path)
      @defs[path] ||= begin
        found = {} #: Hash[Integer, Prism::DefNode]
        every(Trees.parse(@texts.fetch(path, "")).value) { found[_1.location.start_offset] = _1 if _1.is_a?(Prism::DefNode) }
        found
      end
    end

    # Whether the text of a test makes no view render: the view is called by
    # the names of methods that render nothing, and goes nowhere else.
    # @rbs text: String
    #: (String) -> bool
    def quiet_test?(text)
      held = [] #: Array[Prism::Node]
      every(Trees.parse(text).value) do |node|
        case node
        when Prism::SelfNode then return false if held.none? { _1.equal?(node) }
        when Prism::DefNode
          return false if node.name == :assign || VIEWS.include?(node.name)

          hold(node.receiver, held)
        when Prism::SingletonClassNode then hold(node.expression, held)
        when Prism::AssocNode
          # `type: :helper` is the kind of the group.
          held << node.value if node.key.slice == "type:"
        when Prism::SymbolNode, Prism::StringNode
          next if held.any? { _1.equal?(node) }

          said = node.unescaped.scrub
          return false if VIEWS.include?(said.to_sym) || said == HELD || said.match?(RENDER)
        when Prism::InstanceVariableReadNode then return false if node.name == HELD.to_sym
        when Prism::CallNode
          on = node.receiver
          hold(on, held)
          if on.is_a?(Prism::CallNode) && on.receiver.nil? && STUBS.include?(on.name) && doubled?(node) && !text.match?(RUNS_ON)
            held.concat((on.arguments&.arguments || []).select { view?(_1) })
          end
          if view?(on)
            held << on if on
            return false unless node.name == :assign || quiet_call?(node)
          elsif on.nil? || on.is_a?(Prism::SelfNode)
            return false if node.name.match?(RENDER) || OPENS.include?(node.name) || (view?(node) && held.none? { _1.equal?(node) })

            # A group may include a module of helpers and call them itself.
            return false unless !given?(node.name) || quiet?(node.name)
            return false unless @elsewhere[node.name].all? { |one| (body = one.def && defs(one.path)[one.offset]) && calls(body)&.none? { |name| name.match?(RENDER) || OPENS.include?(name) || VIEWS.include?(name) } }
          elsif node.name == :assign || node.name == :view_context
            # A view that is not the test's own.
            return false
          end
        end
      end
      true
    end

    # Whether a class of the text takes tests from another class of the app.
    # @rbs text: String
    #: (String) -> bool
    def inherits?(text)
      every(Trees.of(text).value) { |node| return true if node.is_a?(Prism::ClassNode) && (parent = node.superclass) && !parent.slice.match?(PARENTS) }
      false
    end

    # Whether a call gives a stub on the view what stands for a method.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def doubled?(call)
      first = call.arguments&.arguments&.first or return false
      given = head(first)
      given.is_a?(Prism::CallNode) && DOUBLES.include?(given.name)
    end

    # The first call of a chain.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Prism::Node
    def head(node) = node.is_a?(Prism::CallNode) && (on = node.receiver) ? head(on) : node

    # A node and all below it, each before the ones it holds.
    # @rbs tree: Prism::Node
    #: (Prism::Node) { (Prism::Node) -> void } -> void
    def every(tree)
      nodes = [tree] #: Array[Prism::Node]
      while (node = nodes.pop)
        yield node
        nodes.concat(node.compact_child_nodes)
      end
    end

    # A self that a call or a def stands on goes nowhere.
    # @rbs node: Prism::Node?
    # @rbs held: Array[Prism::Node]
    #: (Prism::Node?, Array[Prism::Node]) -> void
    def hold(node, held)
      held << node if node.is_a?(Prism::SelfNode)
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def view?(node) = node.is_a?(Prism::CallNode) && VIEWS.include?(node.name) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))

    # Whether a call on a view runs a method that renders nothing.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def quiet_call?(call)
      name = called(call)
      !name.nil? && quiet?(name)
    end

    # The method that a call runs, nil where the text does not name it.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Symbol?
    def called(call)
      return call.name unless ClosedWorld::SENDS.include?(call.name)

      first = call.arguments&.arguments&.first
      first.unescaped.scrub.to_sym if first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
    end

    # Whether each method of the name renders nothing, with all that it calls
    # on the view: the defs of the app, or a library's where it has none.
    # @rbs name: Symbol
    #: (Symbol) -> bool
    def quiet?(name)
      return true if @quiet.include?(name)

      reached = Set[name] #: Set[Symbol]
      pending = [name] #: Array[Symbol]
      while (one = pending.pop)
        return false if one.match?(RENDER) || OPENS.include?(one) || @patterns.any? { _1.match?(one) }

        made = @made[one]
        return false if made.empty? && !PLAIN.include?(one) && !one.match?(ROUTE)

        made.each do |each|
          body = defs(each.path)[each.offset] if each.def
          names = body && calls(body) or return false
          names.each { |found| pending << found if reached.add?(found) }
        end
      end
      @quiet.merge(reached)
      true
    end

    # What a def calls on its self, nil where self goes anywhere else or the
    # text does not name the method.
    # @rbs body: Prism::DefNode
    #: (Prism::DefNode) -> Array[Symbol]?
    def calls(body)
      held = [] #: Array[Prism::Node]
      found = [] #: Array[Symbol]
      [body.parameters, body.body].compact.each do |part|
        every(part) do |node|
          case node
          when Prism::SelfNode then return if held.none? { _1.equal?(node) }
          when Prism::ForwardingSuperNode, Prism::SuperNode then return unless PLAIN.include?(body.name) || body.name.match?(ROUTE)
          when Prism::CallNode
            on = node.receiver
            next unless on.nil? || on.is_a?(Prism::SelfNode)

            hold(on, held)
            name = called(node) or return
            found << name
            # `rows.map(&method(:line))`.
            if name == :method
              first = node.arguments&.arguments&.first
              return unless first.is_a?(Prism::SymbolNode)

              found << first.unescaped.scrub.to_sym
            end
          end
        end
      end
      found - [:method]
    end
  end
end
