declare global {
	namespace App {
		interface PageState {
			/** Logout sem a revogação confirmada pela API (o login avisa). */
			signOut?: 'incomplete';
		}
	}
}

export {};
