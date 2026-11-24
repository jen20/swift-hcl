/// The JSON syntax of HCL. It parses JSON files and gives the core HCL
/// structure types for the data in them.
///
/// It is not a general JSON parser. It maps the JSON information model to
/// the HCL information model with fixed conventions for the structure.
///
/// Most callers do not use it directly, but through the functions that
/// parse files of either syntax.
public enum HCLJSON {}
