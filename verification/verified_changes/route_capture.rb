# frozen_string_literal: true

require_relative "finder_callbacks"

module VerifiedChanges
  class RouteCapture < FinderCallbacks
    def self.key(method)
      return unless project(method)&.last == :parameter
      read = method.body.body.first.value.arguments.arguments.first
      read.arguments.arguments.first.unescaped
    end

    # A snapshot only speaks for this request and this exact key.
    def self.shape(path, key)
      return :other if path.key?(key)
      return :missing unless path.key?(key.to_sym)
      path.fetch(key.to_sym).instance_of?(String) ? :scalar : :other
    end

    def self.check_paths(samples)
      code = +"import RouteCapture\nopen RouteCapture\n"
      samples.each_with_index do |(path, key), i|
        s = shape(path, key)
        goal = "(∀ q b, CallbackRoot.initialized [step (param .#{s} q b)] = true)"
        code << "theorem checked#{i} : #{s == :scalar ? '' : '¬'}#{goal} := by rw [safeEntry] <;> decide\n"
      end
      Constructor.verify(code, models: ReaderContracts::MODELS + %w[CallbackRoot FinderCallback RouteCapture])
    end

    def self.requests(root)
      keys = []
      measure(root) { |m| keys << key(m) }
      keys.compact!
      { app: File.basename(root), pending: keys.size, id: keys.count("id"), distinct_keys: keys.uniq.size }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::RouteCapture.requests(_1) })
end
