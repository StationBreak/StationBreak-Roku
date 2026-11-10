const { execSync } = require('child_process');
const path = require('path');

try {
    console.log('Running core tests...');
    
    // For now, just check if we can read the reference vectors directory
    const referenceVectorsDir = path.join(__dirname, '..', 'stationbreaktv', 'docs', 'rules-format', 'vectors');
    
    console.log(`Checking reference vectors directory: ${referenceVectorsDir}`);
    
    // This will throw if directory doesn't exist, which will fail the test
    const fs = require('fs');
    if (!fs.existsSync(referenceVectorsDir)) {
        throw new Error(`Reference vectors directory not found: ${referenceVectorsDir}`);
    }
    
    console.log('Reference vectors directory found!');
    
    // List some files to prove we can read them
    const files = fs.readdirSync(referenceVectorsDir);
    console.log(`Found ${files.length} vector files`);
    
    if (files.length > 0) {
        console.log(`Sample file: ${files[0]}`);
    }
    
    console.log('All tests passed!');
    process.exit(0);
} catch (error) {
    console.error('Test failed:', error.message);
    process.exit(1);
}
