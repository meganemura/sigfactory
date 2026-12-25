# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "declarations"
require_relative "false_signatures"
require_relative "outline"
require_relative "signatures"
require_relative "trees"

module Sigfactory
  # What the checked code calls on a class of a library whose signature does
  # not declare it:
  #
  #     Net::HTTPResponse.new("1.1", "200", "OK")
  #
  # The signature of net-http says nothing of `initialize`, so the checker
  # reads the one of every object, which takes no argument, and refuses all
  # three. So is a private method that the app calls where it reopens the
  # class. Only the booted app knows what such a method takes, so it is asked,
  # and Signatures writes the method untyped with the parameters Ruby gives.
  #
  # Two places count: a `new` with arguments on a constant, and a call with no
  # receiver in a def of a class that the text reopens. A third is a call on
  # Process of a method that Ruby's signatures give to Kernel alone (PROCESS).
  #
  # It is pure: the texts and the declarations in, the questions out. It
  # knows Prism and nothing of Steep, files, or the app.
  module UnsaidMethods
    REDIRECTS = "?in: ::Kernel::redirect_fd, ?out: ::Kernel::redirect_fd, ?err: ::Kernel::redirect_fd" #: String
    STARTS = "::String command, *::String args, ?unsetenv_others: bool, ?pgroup: true | ::Integer, ?umask: ::Integer, #{REDIRECTS}, ?close_others: bool, ?chdir: ::String" #: String
    ENVIRONMENT = "::Hash[::string, ::string?] env" #: String
    # The methods Ruby defines on Process and Kernel at once, with the types
    # Kernel has them under. Ruby's signatures leave them out of Process,
    # where the checker then finds the private ones of every object and
    # refuses `Process.spawn(command)`.
    PROCESS = {
      "abort" => ["(?::string msg) -> bot"],
      "exec" => ["(#{STARTS}) -> bot", "(#{ENVIRONMENT}, #{STARTS}) -> bot"],
      "exit" => ["(?::int | bool status) -> bot"],
      "exit!" => ["(?::int | bool status) -> bot"],
      "fork" => ["() -> ::Integer?", "() { () -> void } -> ::Integer"],
      "spawn" => ["(#{STARTS}) -> ::Integer", "(#{ENVIRONMENT}, #{STARTS}) -> ::Integer"]
    }.freeze #: Hash[String, Array[String]]

    # @rbs texts: Hash[String, String]
    # @rbs declared: Declarations
    #: (Hash[String, String], Declarations) -> Array[FalseSignatures::Claims::Method]
    def self.of(texts, declared)
      known = ->(name) { declared.declared?(name) } #: ^(String) -> bool
      unsaid = ->(name) { declared.library?(name) && !declared.alias?(name) && declared.type_params(name).empty? } #: ^(String) -> bool
      found = texts.flat_map do |path, text|
        next [] unless text.valid_encoding?

        reader = Reader.new
        Trees.parse(text).value.accept(reader)
        made = reader.made.flat_map do |reference, node|
          name = Signatures.resolve(reference, known)
          next [] if !unsaid.call(name) || declared.module?(name) || declared.member?(name, :singleton, "new") || declared.member?(name, :instance, "initialize")

          [question(name, "new", true, path, node), question(name, "initialize", false, path, node)]
        end
        made.concat(reader.started.filter_map do |reference, node|
          next unless Signatures.resolve(reference, known) == "Process" && declared.library?("Process") && !declared.member?("Process", :singleton, node.name.to_s)

          question("Process", node.name.to_s, true, path, node)
        end)
        made + reader.called.filter_map do |name, node|
          next if !unsaid.call(name) || [name, *Signatures::OBJECT_ANCESTORS].any? { declared.answers?(_1, :instance, node.name.to_s) }

          question(name, node.name.to_s, false, path, node)
        end
      end
      found.uniq { [_1.owner, _1.singleton, _1.name] }
    end

    # @rbs owner: String
    # @rbs name: String
    # @rbs singleton: bool
    # @rbs path: String
    # @rbs node: Prism::Node
    #: (String, String, bool, String, Prism::Node) -> FalseSignatures::Claims::Method
    def self.question(owner, name, singleton, path, node)
      at = FalseSignatures::Place.new(path: path, line: node.location.start_line, column: node.location.start_column)
      FalseSignatures::Claims::Method.new(owner: owner, name: name, singleton: singleton, visibility: nil, shapes: [], at: at)
    end
    private_class_method :question

    # The calls of a text that may reach such a method.
    class Reader < Outline::Referrer
      # The constants that a call of `new` with arguments is on.
      attr_reader :made #: Array[[Outline::Reference, Prism::CallNode]]
      # The constants that a call of a name of PROCESS is on.
      attr_reader :started #: Array[[Outline::Reference, Prism::CallNode]]
      # The calls with no receiver in a def of a class, with its name.
      attr_reader :called #: Array[[String, Prism::CallNode]]

      # @rbs @inside: bool

      def initialize #: void
        super
        @made = []
        @started = []
        @called = []
        @inside = false
      end

      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> void
      def visit_call_node(node)
        receiver = node.receiver
        path = Outline.written(receiver)
        @made << [Outline::Reference.new(path: path, nesting: @nesting.dup), node] if path && node.name == :new && node.arguments
        @started << [Outline::Reference.new(path: path, nesting: @nesting.dup), node] if path && PROCESS.key?(node.name.to_s)
        owner = @nesting.first
        @called << [owner, node] if receiver.nil? && @inside && owner
        super
      end

      # @rbs node: Prism::DefNode
      #: (Prism::DefNode) -> void
      def visit_def_node(node)
        before = @inside
        @inside = node.receiver.nil?
        super
        @inside = before
      end

      # A def in it is one of the class's own object.
      # @rbs node: Prism::SingletonClassNode
      #: (Prism::SingletonClassNode) -> void
      def visit_singleton_class_node(node) = nil
    end
  end
end
