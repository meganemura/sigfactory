# frozen_string_literal: true

# Diagnostic perturbation only. This hypothetical overload is NOT sound.
# Keep it confined to a disposable copy and never emit its signatures.
require_relative "format_input"

abort "pass target and generated project" unless ARGV.size == 2
root, generated = ARGV
Dir.mktmpdir do |dir|
  abort "linked input" if %w[app lib sig Steepfile].any? { |part| File.symlink?(File.join(generated, part)) }
  %w[app lib sig Steepfile].each { |part| FileUtils.cp_r(File.join(generated, part), dir) }
  abort "linked signatures" if Dir.glob("#{dir}/sig/**/*", File::FNM_DOTMATCH).any? { |path| File.symlink?(path) }
  base = File.join(dir, "sig/sigfactory")
  files = { common: [File.join(base, "action_controller/instrumentation.rbs")],
            local: Dir.glob("#{base}/**/*_controller.rbs") }
  files[:hash_only] = files.fetch(:local)
  control, before = FormatInput.snapshot(root, dir)
  puts JSON.generate(control: control)
  files.each do |mode, paths|
    saved = {}
    paths.each do |file|
      text = File.read(file)
      next unless text.include?("  def render: ")
      saved[file] = text
      input = mode == :hash_only ? "::Hash[::Symbol, untyped]" : "untyped"
      File.write(file, text.sub("  def render: ", "  def render: (json: #{input}, ?status: untyped) -> ::String | "))
    end
    abort "no declarations" if saved.empty?
    report, after = FormatInput.snapshot(root, dir)
    puts JSON.generate(mode => report, changed: saved.size, new_inputs: FormatInput.check(before, after))
    saved.each { |file, text| File.write(file, text) }
  end
end
