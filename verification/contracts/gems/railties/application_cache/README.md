# Application cache

Rails.cache is a mutable singleton accessor. A configured object need not inherit from Store. Require a booted Store in the actual slot, an intact reader and no visible replacement. Changes outside the inspected code remain an assumption.
