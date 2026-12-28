/** Checks command and model APIs used by scripts and documentation. */
component extends="tests.support.BaseSpec" {

	function run(){
		describe( "Public API", function(){
			it( "keeps all command parameters", function(){
				var expectedParameters = {
					"publish" : "level,preid,dryRun,skipTests,buildID,skipHooks,fixTag,finishPrerelease",
					"gitflow" : "level,preid,dryRun,skipTests,keepBranch,skipHooks,fixTag,finishPrerelease",
					"check"   : "",
					"bump"    : "level,preid,dryRun,allowPrereleaseRetarget",
					"package" : "projectName,version,buildID,branch,skipTests",
					"test"    : "",
					"init"    : "yes,force,docs,ci",
					"notes"   : "version",
					"resume"  : "dryRun",
					"help"    : ""
				};
				for ( var commandName in expectedParameters ) {
					expect( functionArgumentNames( "commands.release." & commandName, "run" ) )
						.toBe( expectedParameters[ commandName ], "release " & commandName );
				}
			} );

			it( "keeps all command defaults", function(){
				expectStringDefaults( "commands.release.publish", [ "level", "preid", "buildID" ], "" );
				for ( var flag in [ "dryRun", "skipTests", "skipHooks", "fixTag", "finishPrerelease" ] ) {
					expect( argumentDefault( "commands.release.publish", "run", flag ) ).toBeFalse();
				}
				expectStringDefaults( "commands.release.gitflow", [ "level", "preid" ], "" );
				for ( var flag in [ "dryRun", "skipTests", "keepBranch", "skipHooks", "fixTag", "finishPrerelease" ] ) {
					expect( argumentDefault( "commands.release.gitflow", "run", flag ) ).toBeFalse();
				}
				expect( argumentDefault( "commands.release.bump", "run", "level" ) ).toBe( "patch" );
				expect( argumentDefault( "commands.release.bump", "run", "preid" ) ).toBe( "" );
				expect( argumentDefault( "commands.release.bump", "run", "dryRun" ) ).toBeFalse();
				expect( argumentDefault( "commands.release.bump", "run", "allowPrereleaseRetarget" ) ).toBeFalse();
				expectStringDefaults( "commands.release.package", [ "projectName", "version", "buildID", "branch" ], "" );
				expect( argumentDefault( "commands.release.package", "run", "skipTests" ) ).toBeFalse();
				for ( var flag in [ "yes", "force", "docs", "ci" ] ) {
					expect( argumentDefault( "commands.release.init", "run", flag ) ).toBeFalse();
				}
				expect( argumentDefault( "commands.release.notes", "run", "version" ) ).toBe( "" );
				expect( argumentDefault( "commands.release.resume", "run", "dryRun" ) ).toBeFalse();
			} );

			it( "keeps all public model functions", function(){
				var expectedFunctions = {
					"models.ProjectConfig"          : "boxJSON,commandExists,configPath,findBinary,get,getRoot,getSettings,init,isPrereleaseBranch,load,moduleVersion,packageIgnores,publishBranchFor,repoPath,slug,version",
					"models.ProjectLocator"         : "configFile,findRoot",
					"models.ProcessRunner"          : "commandExists,findBinary,init,run",
					"models.ReleaseService"         : "checkFinishedWithoutVersion,checkGitflowRelease,commitVersion,finishedWithoutVersion,hasPublished,hookNote,notes,preflight,previewVersion,release,resume,run",
					"models.HookRunner"             : "commandFor,run",
					"models.GitflowService"         : "run",
					"models.RepositoryService"      : "abortMerge,branchesWithPrefix,branchExists,canReachRemote,changedFiles,commitFiles,completeMerge,conflictVersions,createBranch,createTag,currentBranch,deleteBranch,deleteRemoteBranch,deleteTag,fastForward,fetch,fileAt,forProject,forRoot,fullName,gitflowBranches,headCommit,isAncestor,localTag,merge,mergeBase,pullFastForward,push,remoteBranchExists,remoteBranchState,remoteName,remoteTag,remoteUrl,switchTo,tagRelease,tagsAtHead,treeOf,tryMerge,unmergedFiles",
					"models.GitHubProvider"         : "createRelease,releaseArgs,remoteHelp,repo,repoFromUrl,signInState",
					"models.PackageBuilder"         : "buildSource,envFiles,forProject,ignorePatterns,run",
					"models.BuildTokenService"      : "buildText,hasToken,replaceTokens",
					"models.TestRunner"             : "ensureReachable,failedSpecs,lastFailures,lastRunError,printFailures,run,runCommand,runOnce,suitePasses",
					"models.TestServer"             : "runnerUrl,siteUrl",
					"models.VersionBumper"          : "ensureLevel,run",
					"models.ReadinessCheck"         : "run",
					"models.EngineRunner"           : "run",
					"models.ProjectInstaller"       : "run",
					"models.VersionService"         : "compareVersions,finishesPrerelease,highestVersion,isPrerelease,nextVersion,parseVersion,supportedLevels",
					"models.ChangelogService"       : "extractReleaseNotes,mergeChangelogs,moveUnreleasedNotes,repeatedNotes,versionHeadings,withoutReleasedNotes",
					"models.ProjectSettingsService" : "detectTestCommand,detectTestRunner,engineName,ignoreClearingScripts,isModule,mergeIgnores,readableEngineName,recommendedIgnores"
				};
				for ( var componentPath in expectedFunctions ) {
					expect( publicFunctionNames( componentPath ) ).toBe( expectedFunctions[ componentPath ], componentPath );
				}
			} );
		} );
	}

	private void function expectStringDefaults(
		required string componentPath,
		required array argumentNames,
		required string expectedValue
	){
		for ( var argumentName in arguments.argumentNames ) {
			expect( argumentDefault( arguments.componentPath, "run", argumentName ) ).toBe( arguments.expectedValue );
		}
	}

	private string function publicFunctionNames( required string componentPath ){
		var names = [];
		for ( var functionMetadata in meta( arguments.componentPath ).functions ) {
			if ( ( functionMetadata.access ?: "public" ) == "public" ) {
				names.append( functionMetadata.name );
			}
		}
		names.sort( "textnocase" );
		return arrayToList( names );
	}

	private string function functionArgumentNames( required string componentPath, required string functionName ){
		for ( var functionMetadata in meta( arguments.componentPath ).functions ) {
			if ( functionMetadata.name == arguments.functionName ) {
				var names = [];
				for ( var parameter in functionMetadata.parameters ) {
					names.append( parameter.name );
				}
				return arrayToList( names );
			}
		}
		return "";
	}

	private any function argumentDefault(
		required string componentPath,
		required string functionName,
		required string argumentName
	){
		for ( var functionMetadata in meta( arguments.componentPath ).functions ) {
			if ( functionMetadata.name != arguments.functionName ) {
				continue;
			}
			for ( var parameter in functionMetadata.parameters ) {
				if ( parameter.name == arguments.argumentName ) {
					return parameter.default;
				}
			}
		}
		throw(
			type    = "PublicApiSpec.MissingArgument",
			message = "Argument #arguments.argumentName# was not found on #arguments.componentPath#.#arguments.functionName#."
		);
	}
}
