# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "contracts"

module Sigfactory
  # Research gate. A successful fragment check is necessary, not evidence
  # that the application loaded only those fragments.
  module ReaderSafety
    KEY = "<reader safety>" #: String

    # Union over every expanded contract, including dependencies of
    # other members, so a forwarded call cannot escape by changing owner.
    # This is a lower bound on protected names, never a completeness proof.
    #: (Array[Contracts::Member], Array[Contracts::Guard], Array[String]) -> Array[String]
    def self.protected_names(members, guards, writers)
      names = writers.dup
      members.each do |member|
        names << member.name
        names.concat(member.calls).concat(member.by)
      end
      guards.each do |guard|
        names.push(guard.reader, guard.test, guard.callback)
        names.concat(guard.calls).concat(guard.clears)
      end
      names.map { _1.split("#", 2).last.to_s }.uniq
    end

    #: (String, Hash[String, String], Array[String], Array[String]) -> String?
    def self.check(root, checked, slots, methods)
      texts = checked.dup
      inventory(root, texts) || reason(texts, slots, methods) || "unverified application load and hook coverage"
    end

    #: (String, Hash[String, String]) -> String?
    def self.inventory(root, texts)
      %w[app lib config].each do |dir|
        start = File.join(root, dir)
        next unless File.exist?(start) || File.symlink?(start)

        pending = [start]
        while (path = pending.pop)
          relative = path.delete_prefix("#{root}/")
          return "#{relative}: unresolved link" if File.symlink?(path)
          if File.directory?(path)
            pending.concat(Dir.children(path).sort.reverse.map { File.join(path, _1) })
            next
          end
          next unless path.end_with?(".rb", ".rake", ".ru")

          return "#{relative}: not a regular file" unless File.file?(path)

          texts[relative] ||= File.read(path, encoding: "UTF-8")
        end
      end
      nil
    rescue SystemCallError, EncodingError => error
      "unreadable application input (#{error.class})"
    end

    # Only the fragment harness supplies a stock Module and inert hooks.
    #: (Hash[String, String], Array[String], Array[String], ?stock_macros: bool) -> String?
    def self.reason(texts, slots, methods, stock_macros: false)
      texts.each do |path, text|
        return "#{path}: invalid encoding" unless text.valid_encoding?
        tree = Prism.parse(text)
        return "#{path}: incomplete parse" unless tree.success?

        queue = [tree.value] #: Array[Prism::Node]
        while (node = queue.pop)
          case node
          # Plain grouping and Ruby truth tests do not dispatch. Check
          # both operands in context, even when one appears unreachable.
          when Prism::BeginNode
            return "#{path}:#{node.location.start_line}: #{node.type}" if node.rescue_clause || node.else_clause || node.ensure_clause

            queue.concat(node.compact_child_nodes.reverse)
            next
          when Prism::ParenthesesNode, Prism::AndNode, Prism::OrNode,
               Prism::ProgramNode, Prism::StatementsNode, Prism::IfNode, Prism::UnlessNode, Prism::ElseNode,
               Prism::LocalVariableWriteNode, Prism::LocalVariableReadNode, Prism::TrueNode, Prism::FalseNode,
               Prism::NilNode, Prism::IntegerNode, Prism::StringNode, Prism::SymbolNode, Prism::InstanceVariableReadNode
            queue.concat(node.compact_child_nodes.reverse)
            next
          when Prism::InstanceVariableWriteNode
            unless slots.include?(node.name.to_s)
              queue << node.value
              next
            end
          when Prism::CallNode
            next if stock_macros && inert_attribute?(node, slots, methods)
          end
          return "#{path}:#{node.location.start_line}: #{node.type}"
        end
      end
      nil
    end

    # The fragment relies on stock installation behavior throughout.
    # Even a disjoint slot must not replace the installation machinery
    # when the receiving module is itself a singleton class.
    # Class undefines part of Module's API, including module_function.
    INSTALLATION = (Class.instance_methods + Class.private_instance_methods +
                    Module.instance_methods + Module.private_instance_methods).map(&:to_s).to_set.freeze #: Set[String]

    #: (Prism::CallNode, Array[String], Array[String]) -> bool
    def self.inert_attribute?(node, slots, methods)
      return false unless node.receiver.nil? && node.block.nil? && %i[attr_reader attr_writer attr_accessor].include?(node.name)

      args = node.arguments or return false
      args.arguments.all? do |arg|
        next false unless arg.is_a?(Prism::SymbolNode) || arg.is_a?(Prism::StringNode)

        name = arg.unescaped
        next false if INSTALLATION.include?(name) || INSTALLATION.include?("#{name}=")

        name.match?(/\A[a-zA-Z_]\w*\z/) && !slots.include?("@#{name}") && !methods.include?(name) && !methods.include?("#{name}=")
      end
    end
  end
end
