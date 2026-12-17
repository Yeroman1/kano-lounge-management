import {
  provisionEmployee,
  ProvisionEmployeeInput,
} from '../src/modules/employees/provisioning.service';

interface ParsedArgs {
  email?: string;
  name?: string;
  role?: string;
  phone?: string;
  password?: string;
}

function parseArgs(argv: string[]): ParsedArgs {
  const args: ParsedArgs = {};

  for (let index = 0; index < argv.length; index += 1) {
    const token = argv[index];
    if (!token.startsWith('--')) {
      continue;
    }

    const key = token.slice(2);
    const value = argv[index + 1];
    if (value === undefined || value.startsWith('--')) {
      throw new Error(`Missing value for --${key}.`);
    }

    switch (key) {
      case 'email':
        args.email = value;
        break;
      case 'name':
        args.name = value;
        break;
      case 'role':
        args.role = value;
        break;
      case 'phone':
        args.phone = value;
        break;
      case 'password':
        args.password = value;
        break;
      default:
        throw new Error(`Unknown option --${key}.`);
    }

    index += 1;
  }

  return args;
}

function printUsage(): void {
  console.log(
    [
      'Usage: npm run employee:provision -- --email <email> --name "<full name>" --role <role> [--phone <phone>] [--password <password>]',
      '',
      'Roles: admin | baker | bakery_cashier | drinks_cashier | waiter',
      '',
      'If --password is omitted, a unique temporary password is generated and printed once.',
      'Run this from the server/ directory on a trusted machine with server/.env configured.',
    ].join('\n'),
  );
}

async function main(): Promise<void> {
  const args = parseArgs(process.argv.slice(2));

  if (!args.email || !args.name || !args.role) {
    printUsage();
    process.exitCode = 1;
    return;
  }

  const input: ProvisionEmployeeInput = {
    email: args.email,
    fullName: args.name,
    role: args.role as ProvisionEmployeeInput['role'],
    phone: args.phone ?? null,
    password: args.password,
  };

  const result = await provisionEmployee(input);

  console.log('Employee provisioned successfully (server-side CLI).');
  console.log(`  userId : ${result.userId}`);
  console.log(`  name   : ${result.fullName}`);
  console.log(`  email  : ${result.email}`);
  console.log(`  role   : ${result.role}`);
  console.log(`  status : ${result.created ? 'created' : 'updated'}`);
  console.log(`  password: ${result.password}`);
  console.log(
    '\nDeliver this password to the employee securely. It is shown only once.',
  );
}

main().catch((error: unknown) => {
  console.error('Employee provisioning failed:', error);
  process.exitCode = 1;
});
