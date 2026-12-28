/**
 * Finds and replaces the build tokens in the text of one file.
 *
 * A build token is a short piece of text that the build replaces: one for the version and one
 * for the build ID. The README section "Add the version to your files" shows both. This
 * component does not read or write files. PackageBuilder gives it the text of each file.
 *
 * The text can be a whole program file, read as ISO-8859-1. Do not search it with
 * findNoCase() or replaceNoCase(). Both make an upper-case copy of the text, and Java copies
 * the whole text again for each byte 223 in it. A program file of 10 MB then takes more than
 * a minute. The patterns below ignore case for the letters a to z only, so one search reads
 * the text once.
 */
component {

	// Each token is built from two parts, so a build of this module cannot find the token text
	// in this file and replace it.
	variables.versionToken = "@build." & "version@";
	variables.buildToken   = "@build." & "number@";

	variables.versionPattern   = tokenPattern( variables.versionToken );
	variables.buildPattern     = tokenPattern( variables.buildToken );
	// Any other branch writes a snapshot marker in place of "+" and the build token.
	variables.snapshotPattern  = tokenPattern( "+" & variables.buildToken );

	/**
	 * Returns true when the text contains a build token. Upper and lower case both match.
	 *
	 * @text The text of one file.
	 */
	boolean function hasToken( required string text ){
		return variables.versionPattern.matcher( arguments.text ).find()
			|| variables.buildPattern.matcher( arguments.text ).find();
	}

	/**
	 * Returns the text with the build tokens replaced. All other text stays the same.
	 *
	 * The version token becomes the version. On the publish branch, the build token becomes the
	 * build ID. On any other branch, "+" and the build token become "-snapshot", and a build
	 * token without "+" stays.
	 *
	 * @text            The text of one file.
	 * @version         The version to write.
	 * @buildID         The build ID to write.
	 * @onPublishBranch True when the build runs on the branch that publishes this version.
	 */
	string function replaceTokens(
		required string text,
		required string version,
		required string buildID,
		required boolean onPublishBranch
	){
		var updated = replaceAll( variables.versionPattern, arguments.text, arguments.version );
		return replaceAll(
			arguments.onPublishBranch ? variables.buildPattern : variables.snapshotPattern,
			updated,
			buildText( arguments.buildID, arguments.onPublishBranch )
		);
	}

	/**
	 * Returns the text that the build writes for the build token: the build ID on the publish
	 * branch, and "-snapshot" on any other branch.
	 *
	 * @buildID         The build ID.
	 * @onPublishBranch True when the build runs on the branch that publishes this version.
	 */
	string function buildText( required string buildID, required boolean onPublishBranch ){
		return arguments.onPublishBranch ? arguments.buildID : "-snapshot";
	}

	/** Returns a pattern that matches the exact token text in upper or lower case. */
	private any function tokenPattern( required string token ){
		var pattern = createObject( "java", "java.util.regex.Pattern" );
		return pattern.compile( pattern.quote( arguments.token ), javacast( "int", pattern.CASE_INSENSITIVE ) );
	}

	/** Replaces every match with the value as plain text. "$" and "\" in the value stay as they are. */
	private string function replaceAll( required any pattern, required string text, required string value ){
		var quoted = createObject( "java", "java.util.regex.Matcher" ).quoteReplacement( arguments.value );
		return arguments.pattern.matcher( arguments.text ).replaceAll( quoted );
	}
}
