- Recognize a keyword before an empty hash splat in calls such as
  `pack(size: 1, **{})`. A later unknown splat still blocks the keyword.
