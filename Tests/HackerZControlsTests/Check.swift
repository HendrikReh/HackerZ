import Testing

/// `#expect` for something that changes what it is asked about, which the macro does not allow.
func check(_ yes: Bool, _ comment: Comment? = nil, at place: SourceLocation = #_sourceLocation) { #expect(yes, comment, sourceLocation: place) }
