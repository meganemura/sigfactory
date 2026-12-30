# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "temp_paths"

module Sigfactory
  # The process behind a pipe that `IO.popen` opened:
  #
  #     IO.popen(["convert", path]) do |out|
  #       Timeout.timeout(10) { IO.copy_stream(out, file) }
  #     rescue Timeout::Error
  #       Process.kill(:KILL, out.pid)
  #     end
  #
  # `IO#pid` gives an Integer or nil, since an IO of another kind has no
  # process. The one of popen has its pid until `reopen` puts another stream
  # in its place, and a closed one raises. `edits` writes
  # `(out.pid||::Kernel.raise)` in place of each read of the pid of a local
  # that holds such a pipe and nothing else, as TempPaths does for a path,
  # whose walk this shares. After any use that may hand the pipe on, the
  # finding stays.
  #
  # It is pure: a tree in, the places of its text and what to write there out.
  # It knows Prism and nothing of Steep or files.
  class PipePids < TempPaths
    CALLED = /\bpopen\b/ #: Regexp

    CLASSES = %w[IO ::IO].freeze #: Array[String]

    # What a pipe may be asked and still be the same one after.
    KEEPS = %i[
      pid write print puts printf << putc syswrite binmode flush close close_read close_write closed? read gets getc getbyte each_line each_char each_byte readlines readline readchar
      readpartial read_nonblock write_nonblock sysread eof? eof set_encoding external_encoding fileno sync sync= wait_readable wait_writable ready? nil?
    ].freeze #: Array[Symbol]

    private

    #: () -> Symbol
    def asked = :pid

    # Where a write that gives the local a new pipe ends, or nil for any
    # other write.
    # @rbs way: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Integer?
    def start(way)
      node = way.fetch(-1)
      if node.is_a?(Prism::LocalVariableWriteNode)
        value = node.value
        return (node.location.end_offset if value.is_a?(Prism::CallNode) && pipe?(value) && value.block.nil?)
      end
      node.location.end_offset if yielded?(way) { pipe?(_1) }
    end

    # `IO.popen("-")` runs the block in the child too, with nil.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def pipe?(call) = call.name == :popen && CLASSES.include?(call.receiver&.slice)

    # @rbs way: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def keeps?(way)
      read, call = way[-1], way[-2]
      return KEEPS.include?(call.name) if call.is_a?(Prism::CallNode) && read.equal?(call.receiver)

      copied?(way)
    end
  end
end
