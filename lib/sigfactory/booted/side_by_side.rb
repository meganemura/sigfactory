# frozen_string_literal: true
# rbs_inline: enabled

require "etc"

module Sigfactory
  # Runs inside the app: a list and a block that reads one part of it in, what
  # the block gives for each part out. Each part runs in a process of its own,
  # one a processor, since what an app's libraries say takes minutes to read
  # on one. A thread would gain nothing, as Ruby runs one at a time.
  #
  # The block may only read: what it changes stays in the child, so it gives
  # back what it remembered too, and that comes as a copy. It knows nothing of what the parts are.
  module SideBySide
    # A shorter list is read here, since a copy of a large app costs more.
    SHORT = 400 #: Integer

    # The processes at most, since each may come to hold a part of the app's
    # memory for itself.
    MOST = 4 #: Integer

    # The items of a part stand in their order, but the parts are dealt like
    # cards, so that a run of long files does not fall to one of them. Where
    # a child gives nothing back, its part is read here.
    # @rbs items: Array[Item]
    # @rbs parts: Integer
    #: [Item, Value] (Array[Item], ?parts: Integer) { (Array[Item]) -> Value } -> Array[Value]
    def self.read(items, parts: [Etc.nprocessors, MOST].min, &block)
      return [block.call(items)] if items.size < SHORT || parts < 2 || !Process.respond_to?(:fork)

      dealt = items.each_with_index.group_by { |_, index| index % parts }.values.map { |rows| rows.map(&:first) }
      own, *others = dealt
      children = others.map { child(_1, &block) }
      [block.call(own || []), *children.zip(others).map { |child, part| answer(child) { block.call(part || []) } }]
    end

    # @rbs part: Array[Item]
    #: [Item, Value] (Array[Item]) { (Array[Item]) -> Value } -> [Integer, IO]
    def self.child(part)
      from, to = IO.pipe
      to.binmode
      pid = fork do
        from.close
        to.write(Marshal.dump([yield(part)]))
        to.close
      rescue Exception # rubocop:disable Lint/RescueException
        nil
      ensure
        # No exit hook of the app may run a second time.
        exit!(0)
      end #: Integer
      to.close
      [pid, from]
    end
    private_class_method :child

    # @rbs child: [Integer, IO]
    #: [Value] ([Integer, IO]) { () -> Value } -> Value
    def self.answer(child)
      pid, from = child
      text = from.binmode.read
      from.close
      Process.wait(pid)
      Marshal.load(text).first
    rescue ArgumentError, TypeError, EOFError
      yield
    end
    private_class_method :answer
  end
end
