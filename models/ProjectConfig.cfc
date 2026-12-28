/**
 * Loads and checks one project's release settings.
 *
 * A command finds the project root and calls load( root ). This component reads release.json,
 * uses default values for missing settings, and gets values from box.json when needed. It
 * checks the final settings and provides project paths and access to git and gh commands.
 *
 * Projects change release behavior through release.json. They never edit the module.
 */
component {

	property name="locator"         inject="ProjectLocator@commandbox-release";
	property name="processRunner"   inject="ProcessRunner@commandbox-release";
	property name="versionService"  inject="VersionService@commandbox-release";
	property name="projectSettings" inject="ProjectSettingsService@commandbox-release";

	function init(){
		variables.root        = "";
		variables.configPath  = "";
		variables.touchedKeys = {};
		variables.settings    = {};
		return this;
	}

	/**
	 * Reads and checks the settings for one project.
	 *
	 * @root The project root folder that contains box.json.
	 */
	function load( required string root ){
		variables.root        = reReplace( replace( arguments.root, "\", "/", "all" ), "/+$", "" );
		variables.configPath  = variables.locator.configFile( variables.root );
		variables.touchedKeys = {};
		variables.settings    = loadSettings();
		return this;
	}

	/** Returns all project settings. */
	struct function getSettings(){
		return variables.settings;
	}

	/**
	 * Returns one project setting.
	 *
	 * @key          The setting name, such as "branch".
	 * @defaultValue The value to return when the setting is missing.
	 */
	function get( required string key, defaultValue = "" ){
		return structKeyExists( variables.settings, arguments.key ) ? variables.settings[ arguments.key ] : arguments.defaultValue;
	}

	/**
	 * Converts a project-relative path to a full path.
	 *
	 * @relative A project-relative path, such as "CHANGELOG.md".
	 */
	string function repoPath( required string relative ){
		return variables.root & "/" & arguments.relative;
	}

	/** Returns the full project root path. */
	string function getRoot(){
		return variables.root;
	}

	/** Returns the settings file path or an empty string when no file exists. */
	string function configPath(){
		return variables.configPath;
	}

	/** Returns the installed module version or an empty string when it cannot be read. */
	string function moduleVersion(){
		try {
			return trim( deserializeJSON( fileRead( expandPath( "/commandbox-release/box.json" ) ) ).version ?: "" );
		} catch ( any ignoredException ) {
			return "";
		}
	}

	/** Reads and returns the box.json data for the project. */
	struct function boxJSON(){
		var path = repoPath( "box.json" );
		if ( !fileExists( path ) ) {
			throw( type = "Release.Config", message = "No box.json file was found at #path#. Run release commands inside a CommandBox project." );
		}
		return deserializeJSON( fileRead( path ) );
	}

	/** Returns the box.json slug. It uses the package name when the slug is missing. */
	string function slug(){
		var box = boxJSON();
		return box.slug ?: ( box.name ?: "package" );
	}

	/** Returns the version from box.json. */
	string function version(){
		return boxJSON().version ?: "0.0.0";
	}

	/**
	 * Returns the box.json ignore list as an array of patterns. Returns an empty array if the
	 * list is missing or invalid. ForgeBox treats those cases the same way.
	 */
	array function packageIgnores(){
		var packageData = {};
		try {
			packageData = boxJSON();
		} catch ( any ignoredException ) {
			return [];
		}
		var ignore = packageData.ignore ?: [];
		if ( !isArray( ignore ) ) {
			return [];
		}
		var patterns = [];
		for ( var item in ignore ) {
			if ( isSimpleValue( item ) && len( trim( item ) ) ) {
				patterns.append( trim( item ) );
			}
		}
		return patterns;
	}

	/** Returns true when a program can be found and started. */
	boolean function commandExists( required string name ){
		return variables.processRunner.commandExists( arguments.name );
	}

	/** Returns a program's full path or its original name when no file is found. */
	string function findBinary( required string name ){
		return variables.processRunner.findBinary( arguments.name );
	}

	/** Returns true when release.json lists the branch in prereleaseBranches. Names match exactly. */
	boolean function isPrereleaseBranch( required string name ){
		return arrayFind( variables.settings.prereleaseBranches, arguments.name ) > 0;
	}

	/**
	 * Returns the branch that a release of this version commits, tags, and pushes on. That is the
	 * current branch when it is a prerelease branch and the version is a prerelease. Otherwise it
	 * is the production branch. This function makes no Git calls.
	 *
	 * @version       The version to publish.
	 * @currentBranch The checked-out branch, or HEAD for a detached checkout.
	 */
	string function publishBranchFor( required string version, required string currentBranch ){
		if ( isPrereleaseBranch( arguments.currentBranch ) && variables.versionService.isPrerelease( arguments.version ) ) {
			return arguments.currentBranch;
		}
		return variables.settings.branch;
	}

	// SETTINGS

	/**
	 * Creates the final settings. It starts with defaults, applies file values, and checks the
	 * result.
	 */
	private struct function loadSettings(){
		var result = defaults();

		if ( len( variables.configPath ) && fileExists( variables.configPath ) ) {
			var settingsText = trim( fileRead( variables.configPath ) );
			if ( len( settingsText ) ) {
				var userSettings = "";
				try {
					userSettings = deserializeJSON( settingsText );
				} catch ( any exception ) {
					throw(
						type    = "Release.Config",
						message = "release.json has invalid JSON: #exception.message#. "
							& "Check for values without quotes, extra commas, and single backslashes. "
							& "JSON requires two backslashes for one backslash."
					);
				}
				if ( !isStruct( userSettings ) ) {
					throw( type = "Release.Config", message = "release.json must contain a JSON object, such as { ""branch"": ""main"" }." );
				}
				rejectOldKeys( userSettings );
				result = merge( result, userSettings );
			}
		}

		applyForgeBoxDefault( result );
		fillDerivedDefaults( result );
		cleanCommands( result );
		validate( result );
		return result;
	}

	/**
	 * Returns the settings used when release.json does not provide a value.
	 */
	private struct function defaults(){
		return {
			"requires"           : "",
			"branch"             : "main",
			// Branches that may publish prerelease versions with box release publish, such as [ "develop" ].
			"prereleaseBranches" : [],
			"changelog"          : "CHANGELOG.md",
			// A full URL, or a path on the project's server, such as "/tests/runner.cfm". An empty
			// value uses testbox.runner from box.json or "/tests/runner.cfm".
			"testRunner"         : "",
			// A CommandBox command, such as "run-script test". When set, it runs instead of testRunner.
			"testCommand"        : "",
			"runTests"           : true,
			"remote"             : "origin",
			"gitSync"            : true,
			"requireCleanTree"   : true,
			"coldboxMapping"     : "test-harness/coldbox",
			"stagingDir"         : ".tmp",
			"artifactsDir"       : ".artifacts",
			// The packaged files where the build replaces the version and build tokens. Patterns
			// are relative to the project root. An empty list replaces nothing.
			"tokenFiles"         : [ "/box.json", "/ModuleConfig.cfc", "/ModuleConfig.bx" ],
			"tagPrefix"          : "v",
			"publish"            : { "forgebox" : true, "github" : true },
			"engines"            : [],
			"warmup"             : { "attempts" : 60, "delaySeconds" : 5 },
			// CommandBox commands that the release runs at a set step. An empty value runs nothing.
			"hooks"              : { "beforePublish" : "" }
		};
	}

	/**
	 * Stops if release.json has a setting from build-template 1.x or 2.x. The command cannot
	 * convert the old setting, so it tells the user what to change.
	 */
	private void function rejectOldKeys( required struct userSettings ){
		for ( var oldKey in [ "minimumKitVersion", "excludes", "excludesAdd", "templateVersion" ] ) {
			if ( structKeyExists( arguments.userSettings, oldKey ) ) {
				throw(
					type    = "Release.Config",
					message = "release.json has the old setting ""#oldKey#"". commandbox-release 3.0 does not use it. "
						& "See the README section ""Upgrading from 1.x or 2.x"". Package exclusions now live in the box.json ignore list."
				);
			}
		}
	}

	/**
	 * Sets the default for publish.forgebox when release.json does not set it. A module
	 * publishes to ForgeBox by default. Any other project does not.
	 */
	private void function applyForgeBoxDefault( required struct settings ){
		if ( userTouched( "publish.forgebox" ) ) {
			return;
		}
		var packageData = {};
		try {
			packageData = boxJSON();
		} catch ( any ignoredException ) {
			packageData = {};
		}
		arguments.settings.publish.forgebox = variables.projectSettings.isModule(
			packageData,
			fileExists( repoPath( "ModuleConfig.cfc" ) )
		);
	}

	/**
	 * Fills settings that can be read from the project. The current derived setting is the test
	 * runner URL from testbox.runner in box.json.
	 */
	private void function fillDerivedDefaults( required struct settings ){
		if ( len( trim( arguments.settings.testRunner ) ) ) {
			return;
		}
		var packageData = {};
		try {
			packageData = boxJSON();
		} catch ( any ignoredException ) {
			packageData = {};
		}
		arguments.settings.testRunner = variables.projectSettings.detectTestRunner( packageData );
	}

	/**
	 * Trims testCommand and each hook and removes a leading "box". These commands always run
	 * with box, so "box run-script test" and "run-script test" run the same command.
	 */
	private void function cleanCommands( required struct settings ){
		arguments.settings.testCommand = cleanCommand( arguments.settings.testCommand );
		if ( isStruct( arguments.settings.hooks ) ) {
			for ( var hook in arguments.settings.hooks ) {
				arguments.settings.hooks[ hook ] = cleanCommand( arguments.settings.hooks[ hook ] );
			}
		}
	}

	/** Returns a trimmed command without a leading "box". Returns other values unchanged. */
	private any function cleanCommand( required any value ){
		return isSimpleValue( arguments.value ) ? reReplaceNoCase( trim( arguments.value ), "^box\s+", "" ) : arguments.value;
	}

	/**
	 * Applies one struct over another. It combines nested structs one key at a time. For example,
	 * setting only publish.github keeps the default publish.forgebox value. An array replaces
	 * the full default array so settings do not contain an unexpected mix of both lists.
	 */
	private struct function merge( required struct base, required struct overlay ){
		var result = duplicate( arguments.base );
		for ( var key in arguments.overlay ) {
			var incoming = arguments.overlay[ key ];
			if (
				structKeyExists( result, key )
				&& isStruct( result[ key ] )
				&& isStruct( incoming )
			) {
				result[ key ] = merge( result[ key ], incoming );
				for ( var sub in incoming ) {
					variables.touchedKeys[ key & "." & sub ] = true;
				}
			} else {
				result[ key ] = incoming;
				variables.touchedKeys[ key ] = true;
			}
		}
		return result;
	}

	/** Returns true when the settings file provided a key. */
	private boolean function userTouched( required string key ){
		return structKeyExists( variables.touchedKeys, arguments.key );
	}

	/** Checks every setting after defaults and project values are applied. */
	private void function validate( required struct settings ){
		validateProjectSettings( arguments.settings );
		validatePrereleaseBranches( arguments.settings );
		validateFolderSettings( arguments.settings );
		validateTokenFiles( arguments.settings );
		validatePublishSettings( arguments.settings );
		validateEngineSettings( arguments.settings );
		validateWarmupSettings( arguments.settings );
		validateTestCommand( arguments.settings );
		validateTestRunner( arguments.settings );
		validateHooks( arguments.settings );
		validateRequiredVersion( arguments.settings );
	}

	private void function validateProjectSettings( required struct settings ){
		if ( !len( trim( arguments.settings.branch ) ) ) {
			throw( type = "Release.Config", message = "release.json branch cannot be empty. Enter the release branch, such as ""main""." );
		}
		if ( !len( trim( arguments.settings.changelog ) ) ) {
			throw( type = "Release.Config", message = "release.json changelog cannot be empty. Enter the changelog filename, such as ""CHANGELOG.md""." );
		}
		// Git reads a name that starts with "-" as an option, so the first character must not be "-".
		if ( !isSimpleValue( arguments.settings.remote ) || !reFind( "^[A-Za-z0-9._][A-Za-z0-9._-]*$", arguments.settings.remote ) ) {
			throw( type = "Release.Config", message = "release.json remote must be a Git remote name, such as ""origin""." );
		}
		if ( !isBoolean( arguments.settings.runTests ) ) {
			throw( type = "Release.Config", message = "release.json runTests must be true or false." );
		}
	}

	/**
	 * Checks prereleaseBranches. Each item must be a whole branch name. Git reads a name that
	 * starts with "-" as an option, and HEAD is not a branch. The production branch cannot be
	 * listed, because it publishes every version already.
	 */
	private void function validatePrereleaseBranches( required struct settings ){
		var branches = arguments.settings.prereleaseBranches;
		var valid    = isArray( branches );
		if ( valid ) {
			for ( var name in branches ) {
				if ( !isSimpleValue( name ) || !reFind( "^[A-Za-z0-9._][A-Za-z0-9._/-]*$", name ) || name == "HEAD" ) {
					valid = false;
					break;
				}
			}
		}
		if ( !valid ) {
			throw(
				type    = "Release.Config",
				message = "release.json prereleaseBranches must be a list of branch names, such as [ ""develop"" ]."
			);
		}
		if ( arrayFind( branches, arguments.settings.branch ) ) {
			throw(
				type    = "Release.Config",
				message = "release.json prereleaseBranches cannot list production branch #arguments.settings.branch#."
			);
		}
	}

	/**
	 * Checks the build folders. The build deletes these folders before each run, so each one
	 * must be a subfolder of the project root. An empty value, ".", an absolute path, or a ".."
	 * segment could point the delete at the project itself or at a folder outside it.
	 */
	private void function validateFolderSettings( required struct settings ){
		for ( var key in [ "stagingDir", "artifactsDir" ] ) {
			var value = arguments.settings[ key ];
			var clean = isSimpleValue( value ) ? reReplace( replace( trim( value ), "\", "/", "all" ), "/+$", "" ) : "";
			if (
				!len( clean )
				|| reFind( "^/|^[A-Za-z]:", clean )
				|| arrayFind( listToArray( clean, "/" ), "." )
				|| arrayFind( listToArray( clean, "/" ), ".." )
			) {
				throw(
					type    = "Release.Config",
					message = "release.json #key# must be a folder inside the project, such as "".tmp"". "
						& "The build deletes this folder before each run."
				);
			}
		}
	}

	/** Checks tokenFiles. It must be a list of file patterns. An empty list is allowed. */
	private void function validateTokenFiles( required struct settings ){
		var patterns = arguments.settings.tokenFiles;
		var valid    = isArray( patterns );
		if ( valid ) {
			for ( var pattern in patterns ) {
				if ( !isSimpleValue( pattern ) || !len( trim( pattern ) ) ) {
					valid = false;
					break;
				}
			}
		}
		if ( !valid ) {
			throw(
				type    = "Release.Config",
				message = "release.json tokenFiles must be a list of file patterns, such as [ ""/box.json"", ""/ModuleConfig.cfc"" ]."
			);
		}
	}

	private void function validatePublishSettings( required struct settings ){
		if (
			!isStruct( arguments.settings.publish )
			|| !structKeyExists( arguments.settings.publish, "forgebox" )
			|| !structKeyExists( arguments.settings.publish, "github" )
		) {
			throw( type = "Release.Config", message = "release.json publish must look like { ""forgebox"": true, ""github"": true }." );
		}
		if ( !isBoolean( arguments.settings.publish.forgebox ) || !isBoolean( arguments.settings.publish.github ) ) {
			throw( type = "Release.Config", message = "release.json publish.forgebox and publish.github must be true or false." );
		}
	}

	private void function validateEngineSettings( required struct settings ){
		if ( !isArray( arguments.settings.engines ) ) {
			throw(
				type    = "Release.Config",
				message = "release.json engines must be an array like "
					& "[ { ""name"": ""Lucee 5"", ""configFile"": ""server-lucee@5.json"" } ]."
			);
		}
		for ( var engine in arguments.settings.engines ) {
			if ( !isStruct( engine ) || !structKeyExists( engine, "configFile" ) ) {
				throw(
					type    = "Release.Config",
					message = "Each release.json engine needs a configFile, such as "
						& "{ ""name"": ""Lucee 5"", ""configFile"": ""server-lucee@5.json"" }."
				);
			}
		}
	}

	private void function validateWarmupSettings( required struct settings ){
		if (
			!isStruct( arguments.settings.warmup )
			|| !isNumeric( arguments.settings.warmup.attempts ?: "" )
			|| !isNumeric( arguments.settings.warmup.delaySeconds ?: "" )
		) {
			throw( type = "Release.Config", message = "release.json warmup must look like { ""attempts"": 60, ""delaySeconds"": 5 }." );
		}
	}

	/**
	 * Checks testCommand. It must be one command on one line. A test command runs without a
	 * server, so it cannot test each engine. The settings cannot list engines too.
	 */
	private void function validateTestCommand( required struct settings ){
		var testCommand = arguments.settings.testCommand;
		if ( !isSimpleValue( testCommand ) || reFind( "[\r\n]", testCommand ) ) {
			throw(
				type    = "Release.Config",
				message = "release.json testCommand must be one CommandBox command on one line, such as ""run-script test""."
			);
		}
		if ( len( testCommand ) && arrayLen( arguments.settings.engines ) ) {
			throw(
				type    = "Release.Config",
				message = "release.json has both testCommand and engines. A test command runs without a server, so it cannot test each engine. "
					& "Remove engines to use testCommand, or remove testCommand to test each engine."
			);
		}
	}

	/**
	 * Checks testRunner. It must be a full URL or a path that starts with one "/". TestServer
	 * finds the server for a path when the tests run. A project that sets testCommand does not
	 * use testRunner.
	 */
	private void function validateTestRunner( required struct settings ){
		if ( len( arguments.settings.testCommand ) ) {
			return;
		}
		var runner = arguments.settings.testRunner;
		if ( !isSimpleValue( runner ) || !reFindNoCase( "^(https?://|/[^/])", runner ) ) {
			throw(
				type    = "Release.Config",
				message = "release.json testRunner must be a full URL, such as "
					& """http://127.0.0.1:60310/tests/runner.cfm"", or a path on the project's server, such as ""/tests/runner.cfm""."
			);
		}
	}

	/**
	 * Checks hooks. Each hook must be one CommandBox command on one line. An unknown hook name
	 * stops the release, so a misspelled name does not leave a command that never runs.
	 */
	private void function validateHooks( required struct settings ){
		var hooks = arguments.settings.hooks;
		if ( !isStruct( hooks ) ) {
			throw( type = "Release.Config", message = "release.json hooks must look like { ""beforePublish"": ""deploybot env push --yes"" }." );
		}
		var known = structKeyArray( defaults().hooks );
		for ( var hook in hooks ) {
			if ( !arrayFindNoCase( known, hook ) ) {
				throw(
					type    = "Release.Config",
					message = "release.json hooks has an unknown hook ""#hook#"". The supported hook is: #arrayToList( known, ", " )#."
				);
			}
			if ( !isSimpleValue( hooks[ hook ] ) || reFind( "[\r\n]", hooks[ hook ] ) ) {
				throw(
					type    = "Release.Config",
					message = "release.json hooks.#hook# must be one CommandBox command on one line, such as ""deploybot env push --yes""."
				);
			}
		}
	}

	/**
	 * Stops if the project requires a newer module version. This keeps release commands on the
	 * required version across computers.
	 */
	private void function validateRequiredVersion( required struct settings ){
		var required  = trim( arguments.settings.requires ?: "" );
		var installed = moduleVersion();
		if ( !len( required ) || !len( installed ) ) {
			return;
		}
		if ( variables.versionService.compareVersions( installed, required ) < 0 ) {
			throw(
				type    = "Release.TooOld",
				message = "This project requires commandbox-release #required# or newer. The installed version is #installed#. "
					& "Run: box update commandbox-release --system"
			);
		}
	}
}
