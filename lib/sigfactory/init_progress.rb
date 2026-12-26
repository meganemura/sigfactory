# frozen_string_literal: true
# rbs_inline: enabled

module Sigfactory
  # Booting the app or one inference round can take minutes without
  # returning control to the CLI. Wake even when the stage hasn't changed.
  class InitProgress
    # @rbs @err: IO
    # @rbs @workspace: Workspace

    attr_writer :stage #: String

    #: (IO, Workspace) -> void
    def initialize(err, workspace)
      @err = err
      @workspace = workspace
      @stage = "preparing the project"
    end

    #: (?interval: Float) { () -> Integer } -> Integer
    def watch(interval: 30.0)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      stop = Queue.new #: Thread::Queue[bool]
      worker = Thread.new do
        loop do
          stop.pop(timeout: interval)
          break if stop.closed?

          round = @workspace.inference_round
          elapsed = (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).to_i
          @err.puts "sigfactory init (#{elapsed}s elapsed) #{@stage}#{", round #{round}" if round}"
          @err.flush
        rescue IOError, SystemCallError
          # A disconnected progress reader must not replace the command's
          # status or original exception when the worker is joined.
          break
        end
      end
      begin
        yield
      ensure
        stop.close
        worker.join
      end
    end
  end
end
