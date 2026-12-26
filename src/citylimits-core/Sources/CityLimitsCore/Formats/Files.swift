import CityLimitsFiles

// JSON and its errors are the files package's, but the core's own formats use them throughout, and
// so do the packages over it. They're the core's names too, so those needn't depend on the files.
public typealias JSON = CityLimitsFiles.JSON
public typealias JSONFields = CityLimitsFiles.JSONFields
public typealias FormatError = CityLimitsFiles.FormatError
