/** Runs real release commands in temporary projects with local Git repositories. */
component extends="tests.support.BaseSpec" {

	function beforeAll(){
		fixtureProcess = new tests.support.FixtureProcess( repoRoot() ).start();
	}

	function afterAll(){
		fixtureProcess.stop();
	}

	function run(){
		describe( "Release command integration", function(){
			beforeEach( function(){
				fixtureRoot    = fixtureProcess.createProject();
				originRoot     = "";
			} );

			afterEach( function(){
				deleteDirectory( fixtureRoot );
				deleteDirectory( originRoot );
			} );

			it( "sets up a module without changing box.json scripts", function(){
				writeJSON(
					fixtureRoot & "/box.json",
					{
						name    : "Sample module",
						slug    : "sample-module",
						version : "1.0.0",
						type    : "commandbox-modules",
						testbox : { runner : "http://127.0.0.1:61000/tests/runner.cfm" },
						scripts : { "release" : "keep this command" },
						ignore  : [ "/custom/" ]
					}
				);
				writeJSON( fixtureRoot & "/server-lucee@5.json", { app : { cfengine : "lucee@5" } } );

				var initResult = fixtureProcess.runCommand( fixtureRoot, "release init --yes" );
				expectCommand( initResult, "release init" );

				var packageData = deserializeJSON( fileRead( fixtureRoot & "/box.json" ) );
				var settings    = deserializeJSON( fileRead( fixtureRoot & "/release.json" ) );
				expect( packageData.scripts.release ).toBe( "keep this command" );
				expect( packageData.ignore[ 1 ] ).toBe( "/custom/" );
				expect( arrayToList( packageData.ignore ) ).toInclude( "/tests/" );
				expect( arrayToList( packageData.ignore ) ).toInclude( "**/.*" );
				expect( arrayToList( packageData.ignore ) ).toInclude( "/modules/" );
				expect( settings ).notToHaveKey( "projectType" );
				expect( settings.requires ).toBe( moduleVersion() );
				expect( settings.testRunner ).toBe( "http://127.0.0.1:61000/tests/runner.cfm" );
				expect( settings.publish.forgebox ).toBeTrue();
				expect( settings.publish.github ).toBeTrue();
				expect( settings.engines[ 1 ].name ).toBe( "Lucee 5" );
				expect( settings ).notToHaveKey( "excludes" );
				expect( fileExists( fixtureRoot & "/CHANGELOG.md" ) ).toBeTrue();
				expect( fileExists( fixtureRoot & "/RELEASE.md" ) ).toBeFalse();
				expect( fileRead( fixtureRoot & "/.gitignore" ) ).toInclude( ".artifacts/" );

				var settingsBeforeSecondRun = fileRead( fixtureRoot & "/release.json" );
				var packageBeforeSecondRun  = fileRead( fixtureRoot & "/box.json" );
				var secondRun = fixtureProcess.runCommand( fixtureRoot, "release init --yes --docs" );
				expectCommand( secondRun, "the second release init" );
				expect( fileRead( fixtureRoot & "/release.json" ) ).toBe( settingsBeforeSecondRun );
				expect( fileRead( fixtureRoot & "/box.json" ) ).toBe( packageBeforeSecondRun );
				expect( secondRun.output ).toInclude( "already has the recommended patterns" );
				expect( fileExists( fixtureRoot & "/RELEASE.md" ) ).toBeTrue();

				writeJSON( fixtureRoot & "/release.json", { custom : true } );
				expectCommand( fixtureProcess.runCommand( fixtureRoot, "release init --yes --force" ), "the forced release init" );
				var forcedSettings = deserializeJSON( fileRead( fixtureRoot & "/release.json" ) );
				expect( forcedSettings ).toHaveKey( "publish" );
				expect( forcedSettings ).notToHaveKey( "custom" );
			} );

			it( "sets up a CommandBox module with a test script to use a test command", function(){
				writeJSON(
					fixtureRoot & "/box.json",
					{
						name    : "Sample module",
						slug    : "sample-module",
						version : "1.0.0",
						type    : "commandbox-modules",
						scripts : { "test" : "task run taskFile=tests/Run.cfc" }
					}
				);
				writeJSON( fixtureRoot & "/server.json", { app : { cfengine : "lucee@5" } } );

				var initResult = fixtureProcess.runCommand( fixtureRoot, "release init --yes" );
				expectCommand( initResult, "release init for a module with a test script" );
				expect( initResult.output ).toInclude( "run tests:      yes, with box run-script test" );

				var settings = deserializeJSON( fileRead( fixtureRoot & "/release.json" ) );
				expect( settings.testCommand ).toBe( "run-script test" );
				expect( settings ).notToHaveKey( "testRunner" );
				expect( settings.engines ).toBeEmpty();
			} );

			it( "runs the test command in a new box process", function(){
				// The test command replaces testRunner, so its value is not checked.
				writeBasicProject( "1.0.0", false, [], { runTests : true, testRunner : "not a URL", testCommand : "run-script test" } );
				writeTestTask( fixtureRoot, "tests/Pass.cfc", true );
				writeTestTask( fixtureRoot, "tests/Fail.cfc", false );
				setTestScript( "task run taskFile=tests/Pass.cfc" );

				var passed = fixtureProcess.runCommand( fixtureRoot, "release test" );
				expectCommand( passed, "release test with a passing test command" );
				expect( passed.output ).toInclude( "Running the tests with: box run-script test" );
				expect( passed.output ).toInclude( "Fixture tests passed." );
				expect( passed.output ).toInclude( "The tests passed." );

				setTestScript( "task run taskFile=tests/Fail.cfc" );
				var failed = fixtureProcess.runCommand( fixtureRoot, "release test" );
				expect( failed.exitCode ).notToBe( 0 );
				expect( failed.output ).toInclude( "Failed: fixture > adds -- Expected 2" );
				expect( failed.output ).toInclude( "1 fixture test failed." );
				expect( failed.output ).toInclude( "The test command failed: box run-script test (exit code 1)" );
			} );

			it( "reports that a test command needs no test server", function(){
				writeBasicProject( "1.0.0", false, [], { runTests : true, testCommand : "run-script test" } );

				// The check reports other problems, such as Git, so only the test lines matter here.
				var checkResult = fixtureProcess.runCommand( fixtureRoot, "release check" );
				expect( checkResult.output ).toInclude( "tests:     run during build with: box run-script test" );
				expect( checkResult.output ).toInclude( "ok    test server: not needed (tests run with: box run-script test)" );
				expect( checkResult.output ).toInclude( "ok    box: found at" );
			} );

			it( "sets up a web app that publishes to GitHub only", function(){
				writeJSON( fixtureRoot & "/box.json", { name : "Site", slug : "site", version : "1.0.0", type : "mvc" } );

				expectCommand( fixtureProcess.runCommand( fixtureRoot, "release init --yes" ), "release init for an app" );

				var settings = deserializeJSON( fileRead( fixtureRoot & "/release.json" ) );
				var ignore   = arrayToList( deserializeJSON( fileRead( fixtureRoot & "/box.json" ) ).ignore );
				expect( settings ).notToHaveKey( "projectType" );
				expect( settings.publish.forgebox ).toBeFalse();
				expect( settings.publish.github ).toBeTrue();
				expect( ignore ).toInclude( "!/.htaccess" );
				expect( ignore ).notToInclude( "/modules/" );
			} );

			it( "reports missing box.json ignore patterns until release init adds them", function(){
				writeBasicProject( "1.0.0", false, [ "/custom/" ], {}, "mvc" );

				var checkResult = fixtureProcess.runCommand( fixtureRoot, "release check" );
				expect( checkResult.output ).toInclude( "note  box.json ignore" );
				expect( checkResult.output ).toInclude( "/node_modules/" );
				expect( checkResult.output ).toInclude( "box release init --yes" );
				expect( checkResult.output ).notToInclude( "FIX   box.json ignore" );

				var settingsBefore = fileRead( fixtureRoot & "/release.json" );
				var initResult     = fixtureProcess.runCommand( fixtureRoot, "release init" );
				expectCommand( initResult, "release init on a project with release.json" );
				expect( initResult.output ).toInclude( "release.json already exists" );
				expect( initResult.output ).notToInclude( "Publish to ForgeBox?" );
				expect( fileRead( fixtureRoot & "/release.json" ) ).toBe( settingsBefore );
				var ignore = deserializeJSON( fileRead( fixtureRoot & "/box.json" ) ).ignore;
				expect( ignore[ 1 ] ).toBe( "/custom/" );
				expect( arrayToList( ignore ) ).toInclude( "/node_modules/" );

				var secondCheck = fixtureProcess.runCommand( fixtureRoot, "release check" );
				expect( secondCheck.output ).toInclude( "box.json ignore: has the recommended patterns" );
			} );

			it( "keeps the ColdBox template's postInstall script without a person to ask and notes it", function(){
				var template = "pathExists .env || cp .env.example .env && package set ignore=[]";
				writeJSON( fixtureRoot & "/box.json", { "name" : "Site", "slug" : "site", "version" : "1.0.0", "type" : "mvc", "scripts" : { "postInstall" : template } } );

				var initResult = fixtureProcess.runCommand( fixtureRoot, "release init --yes" );
				expectCommand( initResult, "release init --yes with the template script" );
				expect( initResult.output ).toInclude( "note  The box.json postInstall script runs ""package set ignore""" );
				expect( initResult.output ).toInclude( "To remove the script, run: box release init" );
				var packageData = deserializeJSON( fileRead( fixtureRoot & "/box.json" ) );
				expect( packageData.scripts.postInstall ).toBe( template );
				expect( arrayToList( packageData.ignore ) ).toInclude( "/tests/" );

				var packageBefore = fileRead( fixtureRoot & "/box.json" );
				expectCommand( fixtureProcess.runCommand( fixtureRoot, "release init --yes" ), "the second release init --yes" );
				expect( fileRead( fixtureRoot & "/box.json" ) ).toBe( packageBefore );

				// release.json exists now. Without --yes, the box still cannot answer, so setup must not ask.
				var askResult = fixtureProcess.runCommand( fixtureRoot, "release init" );
				expectCommand( askResult, "release init without --yes" );
				expect( askResult.output ).notToInclude( "Remove the postInstall script from box.json?" );
				expect( fileRead( fixtureRoot & "/box.json" ) ).toBe( packageBefore );

				var checkResult = fixtureProcess.runCommand( fixtureRoot, "release check" );
				expect( checkResult.output ).toInclude( "note  box.json scripts: postInstall empties the ignore list" );
				expect( checkResult.output ).notToInclude( "FIX   box.json scripts" );
			} );

			it( "explains how to upgrade a project that still has build.json", function(){
				writeBasicProject( "1.0.0" );
				fileDelete( fixtureRoot & "/release.json" );
				writeJSON( fixtureRoot & "/build.json", { branch : "master" } );

				var checkResult = fixtureProcess.runCommand( fixtureRoot, "release check" );
				expect( checkResult.exitCode ).notToBe( 0 );
				expect( checkResult.output ).toInclude( "Upgrading from 1.x or 2.x" );
			} );

			it( "shows a version change before applying the same change", function(){
				writeBasicProject( "1.2.3" );
				writeChangelog( true );
				var packageBefore   = fileRead( fixtureRoot & "/box.json" );
				var changelogBefore = fileRead( fixtureRoot & "/CHANGELOG.md" );

				var dryRun = fixtureProcess.runCommand( fixtureRoot, "release bump patch --dryRun" );
				expectCommand( dryRun, "the version practice run" );
				expect( fileRead( fixtureRoot & "/box.json" ) ).toBe( packageBefore );
				expect( fileRead( fixtureRoot & "/CHANGELOG.md" ) ).toBe( changelogBefore );

				var bump = fixtureProcess.runCommand( fixtureRoot, "release bump patch" );
				expectCommand( bump, "release bump patch" );
				expect( deserializeJSON( fileRead( fixtureRoot & "/box.json" ) ).version ).toBe( "1.2.4" );
				expect( fileRead( fixtureRoot & "/CHANGELOG.md" ) ).toInclude( versionHeading( "1.2.4" ) );
				expect( bump.output ).toInclude( "box release publish" );
			} );

			it( "stops beta and alpha changes from changing an active prerelease target", function(){
				for ( var preid in [ "beta", "alpha" ] ) {
					writeBasicProject( "1.2.0-#preid#.3" );
					writeChangelog( true );
					var packageBefore = fileRead( fixtureRoot & "/box.json" );

					var guardedBump = fixtureProcess.runCommand( fixtureRoot, "release bump preminor #preid#" );
					expect( guardedBump.exitCode ).notToBe( 0 );
					expect( guardedBump.output ).toInclude( "release bump prerelease" );
					expect( fileRead( fixtureRoot & "/box.json" ) ).toBe( packageBefore );
				}
			} );

			it( "changes a prerelease target when the flag allows it", function(){
				writeBasicProject( "1.2.0-rc.2" );
				writeChangelog( true );

				var guardedBump = fixtureProcess.runCommand( fixtureRoot, "release bump preminor beta" );
				expect( guardedBump.exitCode ).notToBe( 0 );
				expect( guardedBump.output ).toInclude( "allowPrereleaseRetarget" );

				var allowedBump = fixtureProcess.runCommand( fixtureRoot, "release bump preminor beta --allowPrereleaseRetarget" );
				expectCommand( allowedBump, "the allowed prerelease target change" );
				expect( deserializeJSON( fileRead( fixtureRoot & "/box.json" ) ).version ).toBe( "1.3.0-beta.1" );
			} );

			it( "starts a prerelease from a final version", function(){
				writeBasicProject( "1.0.0" );
				writeChangelog( true );
				var bump = fixtureProcess.runCommand( fixtureRoot, "release bump preminor alpha" );
				expectCommand( bump, "the stable alpha bump" );
				expect( deserializeJSON( fileRead( fixtureRoot & "/box.json" ) ).version ).toBe( "1.1.0-alpha.1" );
			} );

			it( "packages the files that the box.json ignore list allows", function(){
				writeBasicProject( "1.0.0", false, [ "/tests/", "**/*.bak", "/docs/private/" ], { tokenFiles : [ "/version.txt" ] } );
				fileWrite( fixtureRoot & "/version.txt", "@build.version@+@build.number@" );
				fileWrite( fixtureRoot & "/ModuleConfig.cfc", "component {}" );
				writeFile( "tests/not-shipped.txt", "excluded by an anchored folder pattern" );
				writeFile( "docs/public/guide.txt", "shipped" );
				writeFile( "docs/private/secret.txt", "excluded by a nested anchored pattern" );
				writeFile( "models/sub/deep.cfc", "component {}" );
				writeFile( "notes.bak", "excluded at the root" );
				writeFile( "models/notes.bak", "excluded at every depth" );
				writeFile( "includes/build/file.txt", "shipped even though .gitignore lists includes/build/" );
				fileWrite( fixtureRoot & "/.gitignore", "includes/build/" & chr( 10 ) );
				directoryCreate( fixtureRoot & "/emptydir", true, true );

				var buildResult = fixtureProcess.runCommand(
					fixtureRoot,
					"release package projectName=sample version=1.0.0 buildID=abc1234 branch=master --skipTests"
				);
				expectCommand( buildResult, "release package" );

				var artifactRoot = fixtureRoot & "/.artifacts/sample/1.0.0";
				var zipPath      = artifactRoot & "/sample-1.0.0.zip";
				expect( fileExists( zipPath ) ).toBeTrue();
				expect( fileExists( zipPath & ".sha512" ) ).toBeTrue();
				expect( fileExists( zipPath & ".md5" ) ).toBeTrue();

				cfzip( action = "read", file = zipPath, entrypath = "version.txt", variable = "local.versionText" );
				expect( local.versionText ).toBe( "1.0.0+abc1234" );
				var zipNames = zipEntryNames( zipPath );
				expect( zipNames ).toInclude( "models/sub/deep.cfc" );
				expect( zipNames ).toInclude( "docs/public/guide.txt" );
				expect( zipNames ).toInclude( "includes/build/file.txt" );
				expect( zipNames ).toInclude( "ModuleConfig.cfc" );
				expect( zipNames ).notToInclude( "tests/not-shipped.txt" );
				expect( zipNames ).notToInclude( "docs/private/secret.txt" );
				expect( zipNames ).notToInclude( "notes.bak" );
				expect( zipNames ).notToInclude( "models/notes.bak" );
				expect( zipNames ).notToInclude( "release.json" );
				expect( zipNames ).notToInclude( ".gitignore" );

				var staging = fixtureRoot & "/.tmp/sample";
				expect( directoryExists( staging & "/emptydir" ) ).toBeTrue( "empty folders survive" );
				expect( fileExists( staging & "/.gitignore" ) ).toBeFalse();
				expect( directoryExists( staging & "/.tmp" ) ).toBeFalse();
				expect( directoryExists( staging & "/.artifacts" ) ).toBeFalse();
			} );

			it( "keeps custom staging and artifact folders out of the package", function(){
				writeBasicProject( "1.0.0", false, [], { stagingDir : "build-staging", artifactsDir : "build-out" } );
				fileWrite( fixtureRoot & "/source.txt", "shipped" );

				expectCommand(
					fixtureProcess.runCommand( fixtureRoot, "release package projectName=sample version=1.0.0 buildID=abc1234 branch=master --skipTests" ),
					"release package with custom folders"
				);
				var staging = fixtureRoot & "/build-staging/sample";
				expect( fileExists( staging & "/source.txt" ) ).toBeTrue();
				expect( directoryExists( staging & "/build-staging" ) ).toBeFalse();
				expect( directoryExists( staging & "/build-out" ) ).toBeFalse();
				expect( fileExists( fixtureRoot & "/build-out/sample/1.0.0/sample-1.0.0.zip" ) ).toBeTrue();
			} );

			it( "keeps .htaccess and .well-known in a web app package", function(){
				writeBasicProject( "1.0.0", false, [ "**/.*", "!/.htaccess", "!/.well-known/" ], {}, "mvc" );
				fileWrite( fixtureRoot & "/index.cfm", "site" );
				fileWrite( fixtureRoot & "/.htaccess", "RewriteEngine On" );
				fileWrite( fixtureRoot & "/.hidden", "not shipped" );
				writeFile( ".well-known/acme-challenge/token.txt", "shipped" );
				writeFile( ".github/workflows/ci.yml", "not shipped" );

				expectCommand(
					fixtureProcess.runCommand( fixtureRoot, "release package projectName=site version=1.0.0 buildID=abc1234 branch=master --skipTests" ),
					"release package for an app"
				);
				var zipNames = zipEntryNames( fixtureRoot & "/.artifacts/site/1.0.0/site-1.0.0.zip" );
				expect( zipNames ).toInclude( "index.cfm" );
				expect( zipNames ).toInclude( ".htaccess" );
				expect( zipNames ).toInclude( ".well-known/acme-challenge/token.txt" );
				expect( zipNames ).notToInclude( ".hidden" );
				expect( zipNames ).notToInclude( ".github/workflows/ci.yml" );
			} );

			it( "leaves out the folders that box install creates", function(){
				writeBasicProject( "1.0.0", false, [], {}, "mvc" );
				fileWrite( fixtureRoot & "/index.cfm", "site" );
				writeFile( "coldbox/system/Bootstrap.cfc", "component {}" );
				writeFile( "modules/cbvalidation/ModuleConfig.cfc", "component {}" );
				writeFile( "testbox/system/TestBox.cfc", "component {}" );
				writeFile( "modules_app/site/ModuleConfig.cfc", "component {}" );

				var buildResult = fixtureProcess.runCommand( fixtureRoot, "release package projectName=site version=1.0.0 buildID=abc1234 branch=master --skipTests" );
				expectCommand( buildResult, "release package with dependency folders" );
				expect( buildResult.output ).toInclude( "leave out coldbox/, modules/, testbox/ (box install creates them)" );

				var zipNames = zipEntryNames( fixtureRoot & "/.artifacts/site/1.0.0/site-1.0.0.zip" );
				expect( zipNames ).toInclude( "index.cfm" );
				expect( zipNames ).toInclude( "modules_app/site/ModuleConfig.cfc" );
				expect( zipNames ).notToInclude( "coldbox/system/Bootstrap.cfc" );
				expect( zipNames ).notToInclude( "modules/cbvalidation/ModuleConfig.cfc" );
				expect( zipNames ).notToInclude( "testbox/system/TestBox.cfc" );
			} );

			it( "keeps a dependency folder that a box.json pattern puts back", function(){
				writeBasicProject( "1.0.0", false, [ "!/coldbox/" ], {}, "mvc" );
				fileWrite( fixtureRoot & "/index.cfm", "site" );
				writeFile( "coldbox/system/Bootstrap.cfc", "component {}" );
				writeFile( "modules/cbvalidation/ModuleConfig.cfc", "component {}" );

				var buildResult = fixtureProcess.runCommand( fixtureRoot, "release package projectName=site version=1.0.0 buildID=abc1234 branch=master --skipTests" );
				expectCommand( buildResult, "release package that keeps coldbox" );
				expect( buildResult.output ).toInclude( "leave out modules/ (box install creates them)" );

				var zipNames = zipEntryNames( fixtureRoot & "/.artifacts/site/1.0.0/site-1.0.0.zip" );
				expect( zipNames ).toInclude( "coldbox/system/Bootstrap.cfc" );
				expect( zipNames ).notToInclude( "modules/cbvalidation/ModuleConfig.cfc" );
			} );

			it( "warns when the package contains node_modules", function(){
				writeBasicProject( "1.0.0", false, [], {}, "mvc" );
				fileWrite( fixtureRoot & "/index.cfm", "site" );
				writeFile( "node_modules/left-pad/index.js", "module.exports = {};" );

				var buildResult = fixtureProcess.runCommand( fixtureRoot, "release package projectName=site version=1.0.0 buildID=abc1234 branch=master --skipTests" );
				expectCommand( buildResult, "release package with node_modules" );
				expect( buildResult.output ).toInclude( "The package contains node_modules" );
				expect( buildResult.output ).toInclude( " MB)" );
			} );

			it( "stops when the ignore list removes a required file", function(){
				writeBasicProject( "1.0.0", false, [ "/ModuleConfig.cfc" ] );
				fileWrite( fixtureRoot & "/ModuleConfig.cfc", "component {}" );

				var buildResult = fixtureProcess.runCommand( fixtureRoot, "release package projectName=sample version=1.0.0 buildID=abc1234 branch=master --skipTests" );
				expect( buildResult.exitCode ).notToBe( 0 );
				expect( buildResult.output ).toInclude( "ModuleConfig.cfc" );
				expect( buildResult.output ).toInclude( "ignore list" );
			} );

			it( "runs a release practice run without creating or pushing a tag", function(){
				writeBasicProject( "1.0.0", true );
				writeChangelog( false, "1.0.0" );
				fileWrite( fixtureRoot & "/source.txt", "release fixture" );
				createLocalGitRemote();

				var releaseResult = fixtureProcess.runCommand( fixtureRoot, "release publish --dryRun --skipTests" );
				expectCommand( releaseResult, "the release practice run" );
				expect( releaseResult.output ).toInclude( "Nothing will be published, tagged, or pushed" );
				expect( fixtureProcess.runGit( fixtureRoot, [ "tag", "--list" ] ).output ).toBe( "" );
				expect( fixtureProcess.runGit( originRoot, [ "tag", "--list" ] ).output ).toBe( "" );
			} );

			it( "finds the project when a command runs from a child folder", function(){
				writeBasicProject( "1.0.0" );
				directoryCreate( fixtureRoot & "/models", true, true );
				var checkResult = fixtureProcess.runCommand( fixtureRoot & "/models", "release check" );
				expectCommand( checkResult, "release check from a subfolder" );
				expect( checkResult.output ).toInclude( "sample 1.0.0" );
				expect( checkResult.output ).toInclude( "settings: release.json" );
			} );

			it( "uses a local-only tag that already points to the commit", function(){
				writeTaggedReleaseProject();

				var releaseResult = runPublishDryRun();
				expectCommand( releaseResult, "the existing-tag practice run" );
				expect( releaseResult.output ).toInclude( "existing tag v1.0.0" );
				expect( releaseResult.output ).toInclude( "local only" );
				expect( releaseResult.output ).toInclude( "git push origin v1.0.0" );
				expect( releaseResult.output ).notToInclude( "git tag v1.0.0" );
				expect( fixtureProcess.runGit( originRoot, [ "tag", "--list" ] ).output ).toBe( "" );
			} );

			it( "reports when origin already has the existing tag", function(){
				writeTaggedReleaseProject();
				expectGit( fixtureProcess.runGit( fixtureRoot, [ "push", "origin", "v1.0.0" ] ) );

				var releaseResult = runPublishDryRun();
				expectCommand( releaseResult, "the existing-tag practice run" );
				expect( releaseResult.output ).toInclude( "is on origin" );
				expect( releaseResult.output ).notToInclude( "git push origin v1.0.0" );
			} );

			it( "accepts the same existing tag in check and publish", function(){
				writeTaggedReleaseProject();
				expectGit( fixtureProcess.runGit( fixtureRoot, [ "push", "origin", "v1.0.0" ] ) );

				// The check reports other problems, such as gh, so only the version line matters here.
				var checkResult = fixtureProcess.runCommand( fixtureRoot, "release check" );
				expect( checkResult.output ).toInclude( "ok    version: v1.0.0 points to this commit" );
				expect( checkResult.output ).notToInclude( "already released" );
			} );

			it( "uses an annotated tag that origin already has", function(){
				// GitKraken and git flow create annotated tags when they finish a release.
				writeBasicProject( "1.0.0", true );
				writeChangelog( false, "1.0.0" );
				fileWrite( fixtureRoot & "/source.txt", "release fixture" );
				createLocalGitRemote();
				expectGit( fixtureProcess.runGit( fixtureRoot, [ "tag", "-a", "v1.0.0", "-m", "Release 1.0.0" ] ) );
				expectGit( fixtureProcess.runGit( fixtureRoot, [ "push", "origin", "v1.0.0" ] ) );

				var releaseResult = runPublishDryRun();
				expectCommand( releaseResult, "the annotated-tag practice run" );
				expect( releaseResult.output ).toInclude( "existing tag v1.0.0" );
				expect( releaseResult.output ).toInclude( "is on origin" );
			} );

			it( "plans to push the production branch with an existing tag", function(){
				// A Git GUI can finish a release and tag it without pushing the branch.
				writeTaggedReleaseProject();
				commitAndRetag( "later.txt" );

				var releaseResult = runPublishDryRun();
				expectCommand( releaseResult, "the existing-tag practice run" );
				expect( releaseResult.output ).toInclude( "master has commits that are not on origin" );
				expect( releaseResult.output ).toInclude( "git push origin master" );
				expect( releaseResult.output ).toInclude( "git push origin v1.0.0" );
			} );

			it( "does not push the production branch when origin already has the commit", function(){
				writeTaggedReleaseProject();

				var releaseResult = runPublishDryRun();
				expectCommand( releaseResult, "the existing-tag practice run" );
				expect( releaseResult.output ).toInclude( "master is on origin" );
				expect( releaseResult.output ).notToInclude( "git push origin master" );
			} );

			it( "stops when origin has production commits that this checkout does not have", function(){
				writeTaggedReleaseProject();
				expectGit( fixtureProcess.runGit( fixtureRoot, [ "switch", "-c", "other" ] ) );
				fileWrite( fixtureRoot & "/remote.txt", "a commit on origin" );
				expectGit( fixtureProcess.runGit( fixtureRoot, [ "add", "." ] ) );
				expectGit( fixtureProcess.runGit( fixtureRoot, [ "commit", "-m", "Remote" ] ) );
				expectGit( fixtureProcess.runGit( fixtureRoot, [ "push", "origin", "other:master" ] ) );
				expectGit( fixtureProcess.runGit( fixtureRoot, [ "switch", "master" ] ) );
				commitAndRetag( "later.txt" );

				var releaseResult = runPublishDryRun();
				expect( releaseResult.exitCode ).notToBe( 0 );
				expect( releaseResult.output ).toInclude( "origin/master has commits that this checkout does not have" );
			} );

			it( "stops when the existing tag points to another commit on origin", function(){
				writeTaggedReleaseProject();
				expectGit( fixtureProcess.runGit( fixtureRoot, [ "push", "origin", "v1.0.0" ] ) );
				fileWrite( fixtureRoot & "/later.txt", "a later commit" );
				expectGit( fixtureProcess.runGit( fixtureRoot, [ "add", "." ] ) );
				expectGit( fixtureProcess.runGit( fixtureRoot, [ "commit", "-m", "Later" ] ) );
				expectGit( fixtureProcess.runGit( fixtureRoot, [ "tag", "-f", "v1.0.0" ] ) );

				var releaseResult = runPublishDryRun();
				expect( releaseResult.exitCode ).notToBe( 0 );
				expect( releaseResult.output ).toInclude( "different commit" );
			} );

			it( "stops when a local tag for the version points to an older commit", function(){
				writeTaggedReleaseProject();
				fileWrite( fixtureRoot & "/later.txt", "a later commit" );
				expectGit( fixtureProcess.runGit( fixtureRoot, [ "add", "." ] ) );
				expectGit( fixtureProcess.runGit( fixtureRoot, [ "commit", "-m", "Later" ] ) );

				var releaseResult = runPublishDryRun();
				expect( releaseResult.exitCode ).notToBe( 0 );
				expect( releaseResult.output ).toInclude( "already released" );
			} );

			// This command pushes the tag to the local bare origin. The next GitHub Release step
			// fails because gh is missing or no remote uses GitHub. The command stops there and
			// does not send data outside this computer.
			it( "pushes a local-only tag before it tries to create the GitHub Release", function(){
				writeTaggedReleaseProject();
				expectCommand( runPublishDryRun(), "the practice run that builds the zip" );

				var resumeResult = fixtureProcess.runCommand( fixtureRoot, "release resume" );
				expect( resumeResult.exitCode ).notToBe( 0 );
				expect( resumeResult.output ).toInclude( "Pushed tag v1.0.0 to origin" );
				expect( resumeResult.output ).notToInclude( "git push origin master" );
				expect( fixtureProcess.runGit( originRoot, [ "tag", "--list" ] ).output ).toBe( "v1.0.0" );
			} );
		} );
	}

	private void function writeBasicProject(
		required string version,
		boolean publishGitHub = false,
		array ignore          = [],
		struct extraSettings  = {},
		string packageType    = "commandbox-modules"
	){
		var packageData = {
			"name"    : "Sample",
			"slug"    : "sample",
			"version" : arguments.version,
			"type"    : arguments.packageType
		};
		if ( arrayLen( arguments.ignore ) ) {
			packageData[ "ignore" ] = arguments.ignore;
		}
		fileWrite( fixtureRoot & "/box.json", serializeJSON( packageData ) );

		var settings = {
			"branch"           : "master",
			"changelog"        : "CHANGELOG.md",
			"testRunner"       : "http://127.0.0.1:60299/tests/runner.cfm",
			"runTests"         : false,
			"gitSync"          : true,
			"requireCleanTree" : true,
			"publish"          : { "forgebox" : false, "github" : arguments.publishGitHub },
			"engines"          : []
		};
		structAppend( settings, arguments.extraSettings, true );
		writeJSON( fixtureRoot & "/release.json", settings );
	}

	/** Sets the test script in the fixture's box.json. */
	private void function setTestScript( required string script ){
		var packageData = deserializeJSON( fileRead( fixtureRoot & "/box.json" ) );
		packageData[ "scripts" ] = { "test" : arguments.script };
		fileWrite( fixtureRoot & "/box.json", serializeJSON( packageData ) );
	}

	private void function writeFile( required string relative, required string content ){
		var path = fixtureRoot & "/" & arguments.relative;
		var dir  = getDirectoryFromPath( path );
		if ( !directoryExists( dir ) ) {
			directoryCreate( dir, true, true );
		}
		fileWrite( path, arguments.content );
	}

	private string function zipEntryNames( required string zipPath ){
		cfzip( action = "list", file = arguments.zipPath, name = "local.zipEntries" );
		return valueArray( local.zipEntries.name ).toList( "," );
	}

	private void function writeChangelog(
		boolean includeUnreleasedNote = false,
		string releasedVersion = ""
	){
		var lf      = chr( 10 );
		var heading = repeatString( chr( 35 ), 2 ) & " ";
		var content = heading & "[Unreleased]" & lf & lf;
		if ( arguments.includeUnreleasedNote ) {
			content &= "- Pending change" & lf & lf;
		}
		if ( len( arguments.releasedVersion ) ) {
			content &= heading & "[#arguments.releasedVersion#] - 2026-08-07" & lf & lf & "- Release notes" & lf;
		}
		fileWrite( fixtureRoot & "/CHANGELOG.md", content );
	}

	private void function writeTaggedReleaseProject(){
		writeBasicProject( "1.0.0", true );
		writeChangelog( false, "1.0.0" );
		fileWrite( fixtureRoot & "/source.txt", "release fixture" );
		createLocalGitRemote();
		expectGit( fixtureProcess.runGit( fixtureRoot, [ "tag", "v1.0.0" ] ) );
	}

	/** Commits a new file and moves the local v1.0.0 tag to that commit. */
	private void function commitAndRetag( required string fileName ){
		fileWrite( fixtureRoot & "/" & arguments.fileName, "a later commit" );
		expectGit( fixtureProcess.runGit( fixtureRoot, [ "add", "." ] ) );
		expectGit( fixtureProcess.runGit( fixtureRoot, [ "commit", "-m", "Later" ] ) );
		expectGit( fixtureProcess.runGit( fixtureRoot, [ "tag", "-f", "v1.0.0" ] ) );
	}

	private struct function runPublishDryRun(){
		return fixtureProcess.runCommand( fixtureRoot, "release publish --dryRun --skipTests" );
	}

	private void function createLocalGitRemote(){
		originRoot = fixtureRoot & "-origin.git";
		expectGit( fixtureProcess.runGit( fixtureRoot, [ "init" ] ) );
		expectGit( fixtureProcess.runGit( fixtureRoot, [ "symbolic-ref", "HEAD", "refs/heads/master" ] ) );
		expectGit( fixtureProcess.runGit( fixtureRoot, [ "config", "user.email", "tests@example.com" ] ) );
		expectGit( fixtureProcess.runGit( fixtureRoot, [ "config", "user.name", "Release Tests" ] ) );
		expectGit( fixtureProcess.runGit( fixtureRoot, [ "add", "." ] ) );
		expectGit( fixtureProcess.runGit( fixtureRoot, [ "commit", "-m", "Fixture" ] ) );
		directoryCreate( originRoot, true, true );
		expectGit( fixtureProcess.runGit( originRoot, [ "init", "--bare" ] ) );
		expectGit( fixtureProcess.runGit( fixtureRoot, [ "remote", "add", "origin", originRoot ] ) );
		expectGit( fixtureProcess.runGit( fixtureRoot, [ "push", "-u", "origin", "master" ] ) );
	}

	private void function expectGit( required struct result ){
		expectCommand( arguments.result, "Git" );
	}
}
