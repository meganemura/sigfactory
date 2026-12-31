# frozen_string_literal: true

# Which scarp a measurement ran with, and with which of its flags that
# sigfactory leaves off for a user (ScarpProject::EXTENSIONS). Two numbers
# are of one kind only where both agree. It loads sigfactory when asked,
# since the tools that read numbers alone run with no bundle.
module ScarpFlags
  # The rename run has the checked sources and signatures, but no saved
  # answers. Scarp accepts --untyped-answers only with a name:type list.
  #: () -> Array[String]
  def self.for_calls
    return [] if ENV["SIGFACTORY_SCARP_FLAGS"].to_s.empty?

    project.extensions - [project::UNTYPED_ANSWERS]
  end

  # Nothing where no scarp is installed.
  #: () -> Hash[String, untyped]
  def self.row
    return {} unless project.available?

    scarp = { "version" => Scarp::VERSION, "flags" => project.extensions }
    scarp["executable_override"] = true unless ENV["SCARP_EXECUTABLE"].to_s.empty?
    { "scarp" => scarp }
  rescue LoadError
    {}
  end

  def self.project
    require_relative "../../lib/sigfactory"
    Sigfactory::ScarpProject
  end
  private_class_method :project
end
