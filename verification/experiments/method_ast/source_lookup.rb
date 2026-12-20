# frozen_string_literal: true

require "prism"

# A closed sequence of declarations in load order. Never execute input.
# Stops before Object. A miss means only that the supplied prefix ran out.
class SourceLookup
  class Unsupported < StandardError; end

  Slot = Data.define(:owner, :kind, :definition)
  Result = Data.define(:slots) do
    def winner
      slot = slots.find { _1.kind != :miss }
      slot if slot&.kind == :body
    end

    def prefix
      stop = slots.index { _1.kind != :miss }
      stop ? slots.take(stop + 1) : slots
    end

    def reusable?(fresh)
      !winner.nil? && prefix == fresh.prefix
    end
  end

  def self.read(source, target, selector)
    parsed = Prism.parse(source)
    raise Unsupported, "parse failed" unless parsed.success?
    new(parsed.value.statements.body, selector.to_sym).lookup(target.to_s)
  end

  def initialize(nodes, selector)
    @selector = selector
    @classes = {}
    @modules = {}
    @prepends = {}
    @shared = {}
    nodes.each { declare(_1) }
  end

  def lookup(target)
    Result.new(@classes.fetch(target) { raise Unsupported, "unknown class #{target}" })
  end

  private

  def constant(node)
    raise Unsupported, "expected simple constant" unless node.is_a?(Prism::ConstantReadNode)
    node.name.to_s
  end

  # An include merges one module chain at a time. A local duplicate
  # advances the cursor but never moves it backwards. A duplicate across a superclass
  # boundary is skipped without moving the insertion point there.
  def include_chain(host, back, inherited_size, chain)
    cursor = 0
    chain.each do |slot|
      existing = back.index { _1.owner == slot.owner }
      if existing
        @shared[host] = true
        cursor = existing + 1 if existing >= cursor && existing < back.size - inherited_size
      else
        back.insert(cursor, slot)
        cursor += 1
      end
    end
  end

  def declare(node)
    case node
    when Prism::ClassNode
      table = @classes
      inherited = node.superclass ? lookup(constant(node.superclass)).slots : []
    when Prism::ModuleNode
      table = @modules
      inherited = []
    else
      raise Unsupported, "expected class or module"
    end
    name = constant(node.constant_path)
    if @classes.key?(name) || @modules.key?(name)
      raise Unsupported, "reopened #{name}"
    end
    front = []
    back = inherited.dup
    own = Slot.new(name, :miss, nil)
    raise Unsupported, "exception handler" if node.body && !node.body.is_a?(Prism::StatementsNode)
    (node.body&.body || []).each do |stmt|
      case stmt
      when Prism::DefNode
        raise Unsupported, "singleton method" if stmt.receiver
        next unless stmt.name == @selector
        # A heredoc can extend beyond the definition slice used as its ID.
        if stmt.breadth_first_search { |n| n.respond_to?(:opening) && n.opening.to_s.start_with?("<<") }
          raise Unsupported, "non-contiguous method source"
        end
        own = Slot.new(name, :body, stmt.slice.freeze)
      when Prism::CallNode
        args = stmt.arguments&.arguments
        raise Unsupported, "dynamic call" if stmt.receiver || stmt.block || !args
        case stmt.name
        when :include, :prepend
          args.reverse_each do |arg|
            chain = @modules.fetch(constant(arg)) { raise Unsupported, "unknown module" }
            if stmt.name == :include
              include_chain(name, back, inherited.size, chain)
            else
              @prepends[name] = true
              front.unshift(*chain)
            end
          end
        when :undef_method, :remove_method
          unless args.one? && args.first.is_a?(Prism::SymbolNode) && args.first.unescaped == @selector.to_s
            raise Unsupported, "expected one literal selector"
          end
          if stmt.name == :remove_method
            raise Unsupported, "nothing to remove" unless own.kind == :body
            own = Slot.new(name, :miss, nil)
          else
            raise Unsupported, "nothing to undefine" unless Result.new(front + [own] + back).winner
            own = Slot.new(name, :blocked, nil)
          end
        else
          raise Unsupported, "unsupported call #{stmt.name}"
        end
      else
        raise Unsupported, "unsupported #{stmt.type}"
      end
    end
    slots = front + [own] + back
    if slots.uniq(&:owner).size != slots.size ||
       (slots.any? { @prepends[_1.owner] } && slots.any? { @shared[_1.owner] })
      raise Unsupported, "shared ancestor combined with prepend"
    end
    table[name] = slots.freeze
  end
end

if $PROGRAM_NAME == __FILE__
  require "json"
  abort "Usage: ruby source_lookup.rb FILE CLASS SELECTOR" unless ARGV.length == 3
  result = SourceLookup.read(File.read(ARGV[0]), ARGV[1], ARGV[2])
  puts JSON.pretty_generate(order: result.slots.map(&:owner), winner: result.winner&.owner,
                            outcome: result.prefix.last.kind)
end
