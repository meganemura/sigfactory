# frozen_string_literal: true
# rbs_inline: enabled

module Sigfactory
  # Booting the app or one inference round can take minutes without
  # returning control to the CLI. Wake even when the stage hasn't changed.
  class InitProgress
    # @rbs @err: IO
    # @rbs @started: Float
    # @rbs @workspace: Workspace

    attr_writer :stage #: String

    #: (IO, Workspace) -> void
    def initialize(err, workspace)
      @started = now
      @err = err
      @workspace = workspace
      @stage = "preparing the project"
    end

    #: (?interval: Float) { () -> Integer } -> Integer
    def watch(interval: 30.0)
      @started = now
      stop = Queue.new #: Thread::Queue[bool]
      worker = Thread.new do
        loop do
          stop.pop(timeout: interval)
          break if stop.closed?

          report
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

    #: () -> Float
    def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    #: () -> void
    def report
      round = @workspace.inference_round
      @err.puts "sigfactory init (#{(now - @started).to_i}s elapsed) #{@stage}#{", round #{round}" if round}"
      @err.flush
    end
  end

  # Estimate only the rounds. Boot and the final checks have different costs.
  class RbsProgress < InitProgress
    # @rbs @command: String
    # @rbs @preview: bool
    # @rbs @round: Integer?
    # @rbs @first: Float
    # @rbs @since: Float
    # @rbs @lock: Thread::Mutex

    #: (IO, Workspace, ?preview: bool, ?command: String) -> void
    def initialize(err, workspace, preview: false, command: "rbs")
      super(err, workspace)
      @command = command
      @preview = preview
      @stage = "reading project"
      @first = @since = now
      @lock = Mutex.new
    end

    # Rendering the signatures changes what the writer remembers. The
    # parent must finish the checks as if nobody had asked for a preview.
    # Publish the path only after the child has written every file.
    #: () { () -> Hash[String, String] } -> void
    def preview
      return unless @preview

      unless Process.respond_to?(:fork)
        notice("preview unavailable without fork")
        return
      end
      require "tmpdir"
      base = File.expand_path(File.dirname(Workspace::CACHE), @workspace.root)
      FileUtils.mkdir_p(base)
      dir = Dir.mktmpdir("provisional-", base)
      pid = fork do
        begin
          yield.each do |name, text|
            path = File.expand_path(name, dir)
            raise ArgumentError unless path.start_with?("#{dir}/") && path.end_with?(".rbs")

            FileUtils.mkdir_p(File.dirname(path))
            File.write(path, "# Provisional. For drafting only. Recheck against the final signatures.\n#{text}")
          end
          exit!(0)
        ensure
          exit!(1)
        end
      end #: Integer
      if Process.wait2(pid).last.success?
        notice("provisional RBS in #{dir.dump} for drafting only. Final checks are running. Recheck against sig/sigfactory/ after success.")
      else
        FileUtils.remove_entry_secure(dir)
        notice("could not write a preview")
      end
    rescue SystemCallError
      notice("could not write a preview")
    end

    #: (String) -> void
    def notice(message)
      @err.puts "sigfactory #{@command}: #{message}"
      @err.flush
    rescue IOError, SystemCallError
      nil
    end

    #: (Integer?) -> void
    def advance(number)
      @lock.synchronize do
        at = now
        last = @round
        @round = number
        @first = at unless last
        duration = at - @since
        @since = at
        @stage = number ? "inferring types" : "checking signatures"
        emit(at, last, duration) if last
      end
    end

    #: () -> void
    def report
      @lock.synchronize { emit(now, nil, nil) }
    end

    #: (Float, Integer?, Float?) -> void
    def emit(at, last, duration)
      current = @round
      done = current.to_i - 1
      estimate = "unknown"
      if done >= 3 && done < 24 && !@workspace.plain?
        average = (@since - @first) / done
        low = [0, (average * (14 - done) - (at - @since)).floor].max
        high = (average * (24 - done) - (at - @since)).ceil
        estimate = "#{low}-#{high}s (assuming 14-24 rounds)" if high.positive?
      end
      line = "sigfactory #{@command} (#{(at - @started).to_i}s elapsed) #{@stage}"
      line += ", round #{current}" if current
      line += ", round #{last} took #{duration.round(2)}s" if last && duration
      line += ", estimated time left in rounds #{estimate}" if current
      @err.puts line
      @err.flush
    rescue IOError, SystemCallError
      # The command can outlive its progress reader.
      nil
    end
  end
end
