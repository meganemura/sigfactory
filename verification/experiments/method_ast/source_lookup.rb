# frozen_string_literal: true

require "prism"

# A closed sequence of declarations in load order. Never execute input.
# Stops before Object. A miss means only that the supplied prefix ran out.
class SourceLookup
  class Unsupported < StandardError; end

  Slot = Data.define(:owner, :kind, :definition, :calls_super)
  # A module with prepends has two positions during insertion. The
  # leading marker is hidden when paired with its later definition.
  Marker = Data.define(:owner, :origin)
  Result = Data.define(:slots) do
    def winner
      slot = slots.find { _1.kind != :miss }
      slot if slot&.kind == :body
    end

    def prefix
      stop = slots.index { |s| s.kind == :blocked || (s.kind == :body && !s.calls_super) }
      stop ? slots.take(stop + 1) : slots
    end

    # Preserve duplicate occurrences. A required continuation beyond
    # the supplied prefix cannot justify reuse.
    def path
      seen = prefix
      return unless seen.last.kind == :body && !seen.last.calls_super
      seen.select { _1.kind == :body }
    end

    def reusable?(fresh)
      !path.nil? && prefix == fresh.prefix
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
    nodes.each { declare(_1) }
  end

  def lookup(target)
    Result.new(visible(class_chain(target)).freeze)
  end

  private

  def class_chain(name)
    @classes.fetch(name) { raise Unsupported, "unknown class #{name}" }
  end

  def visible(chain)
    chain.filter_map do |entry|
      if entry.is_a?(Marker)
        Slot.new(entry.owner, :miss, nil, false) unless entry.origin
      else
        entry
      end
    end
  end

  def constant(node)
    raise Unsupported, "expected simple constant" unless node.is_a?(Prism::ConstantReadNode)
    node.name.to_s
  end

  # Include sees both sides of the host and inherited entries. Prepend
  # scans only the region before the host. Earlier duplicates never
  # move the insertion cursor backwards.
  def merge_chain(region, inherited_size, chain, earlier = [])
    cursor = 0
    pending = []
    chain.each do |entry|
      same = ->(other) { other.class == entry.class && other.owner == entry.owner }
      next if earlier.any?(&same)
      existing = region.index(&same)
      if existing
        cursor = existing + 1 if existing >= cursor && existing < region.size - inherited_size
        next
      end
      if entry.is_a?(Marker) && entry.origin
        pending << [cursor, entry]
        region.insert(cursor, Marker.new(entry.owner, nil))
      else
        if pending.last && pending.last.last.origin.equal?(entry)
          index, marker = pending.pop
          region[index] = marker
        end
        region.insert(cursor, entry)
      end
      cursor += 1
    end
  end

  def declare(node)
    case node
    when Prism::ClassNode
      table = @classes
      inherited = node.superclass ? class_chain(constant(node.superclass)) : []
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
    own = Slot.new(name, :miss, nil, false)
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
        calls_super = stmt.breadth_first_search do |n|
          n.is_a?(Prism::SuperNode) || n.is_a?(Prism::ForwardingSuperNode)
        end
        own = Slot.new(name, :body, stmt.slice.freeze, !!calls_super)
      when Prism::CallNode
        args = stmt.arguments&.arguments
        raise Unsupported, "dynamic call" if stmt.receiver || stmt.block || !args
        case stmt.name
        when :include, :prepend
          args.reverse_each do |arg|
            chain = @modules.fetch(constant(arg)) { raise Unsupported, "unknown module" }
            if stmt.name == :include
              merge_chain(back, inherited.size, chain, front)
            else
              merge_chain(front, 0, chain)
            end
          end
        when :undef_method, :remove_method
          unless args.one? && args.first.is_a?(Prism::SymbolNode) && args.first.unescaped == @selector.to_s
            raise Unsupported, "expected one literal selector"
          end
          if stmt.name == :remove_method
            raise Unsupported, "nothing to remove" unless own.kind == :body
            own = Slot.new(name, :miss, nil, false)
          else
            raise Unsupported, "nothing to undefine" unless Result.new(visible(front + [own] + back)).winner
            own = Slot.new(name, :blocked, nil, false)
          end
        else
          raise Unsupported, "unsupported call #{stmt.name}"
        end
      else
        raise Unsupported, "unsupported #{stmt.type}"
      end
    end
    slots = front + [own] + back
    slots.unshift(Marker.new(name, own)) if !front.empty? && table.equal?(@modules)
    table[name] = slots.freeze
  end
end

if $PROGRAM_NAME == __FILE__
  require "json"
  abort "Usage: ruby source_lookup.rb FILE CLASS SELECTOR" unless ARGV.length == 3
  result = SourceLookup.read(File.read(ARGV[0]), ARGV[1], ARGV[2])
  puts JSON.pretty_generate(order: result.slots.map(&:owner), winner: result.winner&.owner,
                            dispatch: result.path&.map(&:owner), outcome: result.path ? :body : :unresolved)
end
